import hashlib
import os
import secrets
from datetime import datetime, timezone

from sqlalchemy import BigInteger, Boolean, Float, ForeignKey, Index, JSON, String, create_engine
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

class Base(DeclarativeBase):
    pass

class Device(Base):
    __tablename__ = "devices"
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)

class Scan(Base):
    __tablename__ = "scan_history"
    owner_id: Mapped[str] = mapped_column(ForeignKey("devices.id"), primary_key=True)
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    label_code: Mapped[str] = mapped_column(String(32), nullable=False)
    confidence: Mapped[float] = mapped_column(Float, nullable=False)
    scanned_at_us: Mapped[int] = mapped_column(BigInteger, nullable=False)
    is_simulated: Mapped[bool] = mapped_column(Boolean, nullable=False)
    analysis: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    __table_args__ = (Index("ix_scan_owner_time", "owner_id", "scanned_at_us", "id"),)

def make_engine(url=None):
    url = url or os.environ["DATABASE_URL"]
    if not url.startswith(("postgresql+psycopg://", "sqlite://", "sqlite+pysqlite://")):
        raise ValueError("Use PostgreSQL (psycopg) or SQLite.")
    return create_engine(url, pool_pre_ping=True)

def token_hash(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()

def new_device(session):
    from uuid import uuid4
    token = secrets.token_urlsafe(32)
    device = Device(id=str(uuid4()), token_hash=token_hash(token))
    session.add(device)
    session.commit()
    return device.id, token

EPOCH = datetime(1970, 1, 1, tzinfo=timezone.utc)

def to_us(value: datetime) -> int:
    delta = value.astimezone(timezone.utc) - EPOCH
    return (delta.days * 86400 + delta.seconds) * 1000000 + delta.microseconds
