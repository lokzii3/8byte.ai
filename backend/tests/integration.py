import httpx


def test_task_lifecycle():
    with httpx.Client(base_url="http://frontend") as client:
        assert client.get("/").status_code == 200
        response = client.post("/api/tasks", json={"title": "Pipeline test"})
        assert response.status_code == 201
        task = response.json()
        assert task["completed"] is False
        assert task in client.get("/api/tasks").json()

        url = f"/api/tasks/{task['id']}"
        assert client.delete(url).status_code == 200
        assert task not in client.get("/api/tasks").json()
        assert client.delete(url).status_code == 404
