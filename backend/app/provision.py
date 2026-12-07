"""Run on trusted server console; never embed the token in the app source."""
from sqlalchemy.orm import Session
from .database import Base, make_engine, new_device

def main():
    engine = make_engine()
    Base.metadata.create_all(engine)
    with Session(engine) as session:
        device_id, token = new_device(session)
        print(f"Device ID: {device_id}\nBearer token (store securely): {token}")
    engine.dispose()

if __name__ == "__main__":
    main()
