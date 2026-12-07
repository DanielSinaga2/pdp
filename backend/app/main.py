import re
from contextlib import asynccontextmanager
from datetime import timedelta, timezone
from typing import Annotated
from uuid import UUID

from fastapi import Depends, FastAPI, HTTPException, Query, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select, delete
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert
from sqlalchemy.orm import Session, sessionmaker

from .database import Base, Device, Scan, EPOCH, make_engine, to_us, token_hash
from .schemas import HistoryPage, HistoryRead, HistoryWrite, Label

def create_app(database_url=None):
    engine = make_engine(database_url)
    sessions = sessionmaker(bind=engine, expire_on_commit=False)
    bearer = HTTPBearer(auto_error=False)

    @asynccontextmanager
    async def lifespan(_):
        Base.metadata.create_all(engine)
        yield
        engine.dispose()

    app = FastAPI(title="PadiSehat History API", version="1.0.0", lifespan=lifespan)

    def db_session():
        with sessions() as session:
            yield session

    def owner(
        credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)],
        db: Annotated[Session, Depends(db_session)],
    ) -> str:
        if credentials and re.fullmatch(r"[A-Za-z0-9_-]{43}", credentials.credentials):
            device = db.scalar(select(Device).where(Device.token_hash == token_hash(credentials.credentials)))
            if device:
                return device.id
        raise HTTPException(401, "Invalid device token", headers={"WWW-Authenticate": "Bearer"})

    def as_read(row: Scan) -> HistoryRead:
        return HistoryRead(
            id=row.id, label_code=row.label_code, confidence=row.confidence,
            scanned_at=EPOCH + timedelta(microseconds=row.scanned_at_us),
            is_simulated=row.is_simulated, analysis=row.analysis,
        )

    @app.get("/health")
    def health(db: Annotated[Session, Depends(db_session)]):
        from sqlalchemy import text
        db.execute(text("SELECT 1"))
        return {"status": "ok"}

    @app.put("/v1/history/{scan_id}", response_model=HistoryRead)
    def put_history(
        scan_id: UUID, payload: HistoryWrite,
        owner_id: Annotated[str, Depends(owner)],
        db: Annotated[Session, Depends(db_session)],
    ):
        values = dict(
            owner_id=owner_id, id=str(scan_id), label_code=payload.label_code,
            confidence=payload.confidence, scanned_at_us=to_us(payload.scanned_at),
            is_simulated=payload.is_simulated,
            analysis=payload.analysis.model_dump(mode="json") if payload.analysis else None,
        )
        insert = pg_insert if engine.dialect.name == "postgresql" else sqlite_insert
        statement = insert(Scan).values(**values)
        statement = statement.on_conflict_do_update(
            index_elements=[Scan.owner_id, Scan.id],
            set_={k: v for k, v in values.items() if k not in ("owner_id", "id")},
        )
        db.execute(statement)
        db.commit()
        return HistoryRead(id=scan_id, **payload.model_dump())

    @app.get("/v1/history", response_model=HistoryPage)
    def list_history(
        owner_id: Annotated[str, Depends(owner)],
        db: Annotated[Session, Depends(db_session)],
        label_code: Label | None = None,
        is_simulated: bool | None = None,
        limit: Annotated[int, Query(ge=1, le=100)] = 50,
        offset: Annotated[int, Query(ge=0, le=100000)] = 0,
    ):
        statement = select(Scan).where(Scan.owner_id == owner_id)
        if label_code is not None:
            statement = statement.where(Scan.label_code == label_code)
        if is_simulated is not None:
            statement = statement.where(Scan.is_simulated == is_simulated)
        statement = statement.order_by(Scan.scanned_at_us.desc(), Scan.id.desc()).offset(offset).limit(limit)
        return HistoryPage(items=[as_read(row) for row in db.scalars(statement)], limit=limit, offset=offset)

    @app.get("/v1/history/{scan_id}", response_model=HistoryRead)
    def get_history(
        scan_id: UUID, owner_id: Annotated[str, Depends(owner)],
        db: Annotated[Session, Depends(db_session)],
    ):
        row = db.get(Scan, (owner_id, str(scan_id)))
        if row is None:
            raise HTTPException(404, "History not found")
        return as_read(row)

    @app.delete("/v1/history/{scan_id}", status_code=204)
    def delete_history(
        scan_id: UUID, owner_id: Annotated[str, Depends(owner)],
        db: Annotated[Session, Depends(db_session)],
    ):
        db.execute(delete(Scan).where(Scan.owner_id == owner_id, Scan.id == str(scan_id)))
        db.commit()
        return Response(status_code=204)

    return app
