from uuid import uuid4
import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session
from app.database import Base, make_engine, new_device
from app.main import create_app

@pytest.fixture
def setup(tmp_path):
    url = f"sqlite:///{tmp_path / 'test.db'}"
    engine = make_engine(url)
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        _, one = new_device(db)
        _, two = new_device(db)
    engine.dispose()
    with TestClient(create_app(url)) as client:
        yield client, {"Authorization": f"Bearer {one}"}, {"Authorization": f"Bearer {two}"}

def payload(**changes):
    return dict(label_code="blast", confidence=0.81,
                scanned_at="2026-12-07T10:00:00+07:00", is_simulated=False) | changes

def test_crud_idempotency_and_optional_expert_analysis(setup):
    client, headers, _ = setup
    scan_id = str(uuid4())
    url = f"/v1/history/{scan_id}"
    assert client.get("/health").status_code == 200
    assert client.put(url, json=payload(), headers=headers).status_code == 200
    data = payload(analysis={"severity_percent":25, "cf_score":0.7, "urea_factor":0.52})
    assert client.put(url, json=data, headers=headers).status_code == 200
    page = client.get("/v1/history", headers=headers).json()
    assert len(page["items"]) == 1
    assert page["items"][0]["analysis"]["severity_percent"] == 25
    assert client.get(url, headers=headers).json()["id"] == scan_id
    assert client.delete(url, headers=headers).status_code == 204
    assert client.delete(url, headers=headers).status_code == 204
    assert client.get(url, headers=headers).status_code == 404

def test_owner_isolation(setup):
    client, one, two = setup
    url = f"/v1/history/{uuid4()}"
    assert client.put(url, json=payload(), headers=one).status_code == 200
    assert client.get(url).status_code == 401
    assert client.get(url, headers={"Authorization":"Bearer invalid"}).status_code == 401
    assert client.get(url, headers=two).status_code == 404
    assert client.get("/v1/history", headers=two).json()["items"] == []
    assert client.delete(url, headers=two).status_code == 204
    assert client.get(url, headers=one).status_code == 200

@pytest.mark.parametrize("change", [
    {"confidence":1.1}, {"confidence":-0.1}, {"label_code":"hispa"},
    {"scanned_at":"2026-12-07T10:00:00"}, {"analysis":{"severity_percent":101}},
    {"analysis":{"cf_score":2}}, {"owner_id":"spoof"},
])
def test_validation(setup, change):
    client, headers, _ = setup
    assert client.put(f"/v1/history/{uuid4()}", json=payload(**change), headers=headers).status_code == 422

def test_filter_and_pagination(setup):
    client, headers, _ = setup
    for i in range(3):
        data = payload(label_code="healthy" if i == 2 else "blast",
                       is_simulated=i == 1,
                       scanned_at=f"2026-12-07T10:0{i}:00+07:00")
        assert client.put(f"/v1/history/{uuid4()}", json=data, headers=headers).status_code == 200
    page = client.get("/v1/history?label_code=blast&is_simulated=false", headers=headers).json()
    assert len(page["items"]) == 1
    assert page["items"][0]["label_code"] == "blast"
    first = client.get("/v1/history?limit=1", headers=headers).json()["items"][0]
    second = client.get("/v1/history?limit=1&offset=1", headers=headers).json()["items"][0]
    assert first["label_code"] == "healthy" and second["is_simulated"]
