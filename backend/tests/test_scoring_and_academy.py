import os
import sys
import uuid
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from app.main import app


def run_tests():
    with TestClient(app) as c:
        e = f"sc_{uuid.uuid4().hex[:6]}@verityra.app"
        tok = c.post("/api/v1/auth/register", json={"email": e, "display_name": "Timothy", "password": "Password123!"}).json()["token"]
        h = {"Authorization": f"Bearer {tok}"}

        s1 = c.post(
            "/api/v1/quizzes/submit",
            headers=h,
            json={"category": "All", "score": 3, "total_questions": 5, "is_timed": False, "easy_correct": 1, "medium_correct": 1, "hard_correct": 1},
        ).json()
        assert s1["points_earned"] == 4.5, s1

        s2 = c.post(
            "/api/v1/quizzes/submit",
            headers=h,
            json={"category": "All", "score": 3, "total_questions": 5, "is_timed": True},
        ).json()
        assert s2["points_earned"] == 15.0, s2

        for sc in ("all", "weekly", "church"):
            lb = c.get(f"/api/v1/leaderboard?scope={sc}").json()
            assert len(lb["entries"]) <= 10

        m = c.post("/api/v1/multiplayer/create", headers=h, json={"category": "All"}).json()["match"]
        assert c.delete(f"/api/v1/multiplayer/{m['match_code']}", headers=h).json()["deleted"] is True

        assert len(c.get("/api/v1/academy/characters").json()["characters"]) == 14
        assert len(c.get("/api/v1/academy/timeline").json()["events"]) == 16
        assert len(c.get("/api/v1/academy/geography").json()["locations"]) == 14
        sb = c.post("/api/v1/ai/sermon-builder", json={"topic": "Faith", "version_code": "kjvpce"}).json()
        assert len(sb["supporting_verses"]) == 10
        print("ALL SCORING, TOP-10 LEADERBOARD, DELETE MATCH & EXPANDED ACADEMY TESTS PASSED!")


if __name__ == "__main__":
    run_tests()
