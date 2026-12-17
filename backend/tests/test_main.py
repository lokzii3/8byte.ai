import os
os.environ["DATABASE_URL"] = "sqlite:////tmp/test.db"

from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)

def test_health():
    res = client.get("/health")
    assert res.status_code == 200
    assert res.json() == {"status": "healthy"}

def test_create_and_list_task():
    res = client.post("/api/tasks", json={"title": "Test CI Pipeline"})
    assert res.status_code == 201
    assert res.json()["title"] == "Test CI Pipeline"

    list_res = client.get("/api/tasks")
    assert list_res.status_code == 200
    assert len(list_res.json()) >= 1