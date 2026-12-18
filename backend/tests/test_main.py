import os
os.environ["DATABASE_URL"] = "sqlite:////tmp/test.db"

from fastapi.testclient import TestClient
from app.main import app
from app.main import delete_task
from fastapi import HTTPException
import pytest
from unittest.mock import Mock

client = TestClient(app)

def test_delete_missing_task():
    db = Mock()
    db.query.return_value.filter.return_value.first.return_value = None
    with pytest.raises(HTTPException) as error:
        delete_task(99, db)
    assert error.value.status_code == 404
    db.delete.assert_not_called()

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
