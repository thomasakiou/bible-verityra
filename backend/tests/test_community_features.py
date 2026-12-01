import os
import sys
import uuid
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from app.main import app


def run_tests():
    with TestClient(app) as c:
        conn = c.get("/api/v1/bible/connections/43/3/16?version_code=kjvpce")
        assert conn.status_code == 200 and len(conn.json()["connections"]) >= 1

        ask = c.post("/api/v1/ai/ask", json={"question": "What does the Bible say about dealing with difficult people?", "version_code": "kjvpce"})
        assert ask.status_code == 200 and "Guided Bible Study" in ask.json()["answer"]

        sb = c.post("/api/v1/ai/sermon-builder", json={"topic": "Forgiveness", "version_code": "kjvpce"})
        assert sb.status_code == 200 and len(sb.json()["outline"]) == 3

        assert len(c.get("/api/v1/academy/geography").json()["locations"]) == 8
        assert len(c.get("/api/v1/academy/family-lessons").json()["lessons"]) >= 3

        u1 = f"c1_{uuid.uuid4().hex[:6]}@verityra.app"
        u2 = f"c2_{uuid.uuid4().hex[:6]}@verityra.app"
        t1 = c.post("/api/v1/auth/register", json={"email": u1, "display_name": "Paul", "password": "Password123!"}).json()["token"]
        t2 = c.post("/api/v1/auth/register", json={"email": u2, "display_name": "Barnabas", "password": "Password123!"}).json()["token"]
        h1, h2 = {"Authorization": f"Bearer {t1}"}, {"Authorization": f"Bearer {t2}"}

        grp = c.post("/api/v1/community/groups", headers=h1, json={"name": "Acts Study", "group_type": "study_group", "description": "Studying Acts together"}).json()["group"]
        assert c.post(f"/api/v1/community/groups/{grp['id']}/join", headers=h2).status_code == 200

        post = c.post("/api/v1/community/posts", headers=h1, json={"group_id": grp["id"], "post_type": "testimony", "scripture_reference": "Acts 1:8", "title": "God is faithful", "content": "Encouraged today!"}).json()["post"]
        assert c.post(f"/api/v1/community/posts/{post['id']}/comments", headers=h2, json={"content": "Amen!"}).status_code == 200
        assert c.post(f"/api/v1/community/posts/{post['id']}/report", headers=h2, json={"reason": "Spam"}).json()["reported"] is True

        sess = c.post("/api/v1/community/sessions", headers=h1, json={"group_id": grp["id"], "title": "Friday Prayer & Word", "scripture_reference": "Acts 2", "scheduled_at": "Friday 7pm"}).json()
        assert sess["session"]["title"] == "Friday Prayer & Word"

        fl = c.post("/api/v1/academy/family-lessons", headers=h1, json={"title": "Daniel & the Lions", "age_group": "Ages 6-10", "scripture_reference": "Daniel 6", "story_summary": "Daniel prayed faithfully.", "family_activity": "Pray together.", "quiz_question": "Who shut the lions mouths?", "quiz_answer": "God"}).json()
        assert fl["lesson"]["title"] == "Daniel & the Lions"

        print("ALL COMMUNITY, CONNECTIONS, GEOGRAPHY, SERMON & FAMILY TESTS PASSED!")


if __name__ == "__main__":
    run_tests()
