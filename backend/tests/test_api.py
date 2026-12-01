import os
import sys
import uuid
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from app.main import app


def run_tests():
    with TestClient(app) as client:
        # 1. Health check
        r = client.get("/health")
        assert r.status_code == 200, r.text
        health = r.json()
        print("HEALTH:", health)
        assert health["status"] == "ok"
        assert health["versions_loaded"] >= 15
        assert health["verses_loaded"] > 400000

        # 2. Versions
        r = client.get("/api/v1/bible/versions")
        assert r.status_code == 200, r.text
        versions = r.json()["versions"]
        print(f"VERSIONS COUNT: {len(versions)}")
        assert len(versions) >= 15

        # 3. Books in Hausa (ha_con) vs English (kjvpce)
        r = client.get("/api/v1/bible/books?version_code=ha_con")
        assert r.status_code == 200, r.text
        ha_books = r.json()["books"]
        assert ha_books[0]["localized_name"] == "Farawa"

        # 4. Read chapter (John 3 in kjvpce)
        r = client.get("/api/v1/bible/chapters/kjvpce/43/3")
        assert r.status_code == 200, r.text
        ch = r.json()
        assert ch["book_name"] == "John"
        assert len(ch["verses"]) == 36

        # 5. Compare John 3:16 across all versions
        r = client.get("/api/v1/bible/compare/43/3/16")
        assert r.status_code == 200, r.text
        cmp = r.json()
        print(f"COMPARE John 3:16 versions: {len(cmp['comparisons'])}")
        assert len(cmp["comparisons"]) >= 14

        # 6. Search
        r = client.get("/api/v1/bible/search?q=shepherd&version_code=kjvpce")
        assert r.status_code == 200, r.text
        assert r.json()["count"] > 0

        # 7. Daily verse
        r = client.get("/api/v1/bible/daily-verse?version_code=kjvpce")
        assert r.status_code == 200, r.text
        assert r.json()["reference"]

        # 8. AI Explain & Ask
        r = client.post("/api/v1/ai/explain", json={"book_number": 45, "chapter": 8, "verse": 28, "version_code": "kjvpce"})
        assert r.status_code == 200, r.text
        assert "Romans 8:28" in r.json()["reference"]

        r = client.post("/api/v1/ai/ask", json={"question": "What does the Bible say about forgiveness?", "version_code": "kjvpce"})
        assert r.status_code == 200, r.text
        assert len(r.json()["supporting_verses"]) > 0

        # 9. Auth, Bookmarks, Notes, Reading Plans, Quiz, Prayer
        email = f"test_{uuid.uuid4().hex[:8]}@verityra.app"
        r = client.post("/api/v1/auth/register", json={"email": email, "display_name": "Test Believer", "password": "Password123!"})
        assert r.status_code == 200, r.text
        token = r.json()["token"]
        headers = {"Authorization": f"Bearer {token}"}

        r = client.post("/api/v1/bookmarks", headers=headers, json={"version_code": "kjvpce", "book_number": 43, "chapter": 3, "verse": 16, "highlight_color": "gold"})
        assert r.status_code == 200, r.text

        r = client.get("/api/v1/bookmarks", headers=headers)
        assert r.status_code == 200 and len(r.json()["bookmarks"]) == 1

        r = client.post("/api/v1/notes", headers=headers, json={"version_code": "kjvpce", "book_number": 43, "chapter": 3, "verse": 16, "title": "God's Love", "content": "Foundational verse."})
        assert r.status_code == 200, r.text

        r = client.get("/api/v1/reading-plans", headers=headers)
        assert r.status_code == 200 and len(r.json()["plans"]) >= 5
        plan_id = r.json()["plans"][0]["id"]

        r = client.post(f"/api/v1/reading-plans/{plan_id}/days/1/toggle", headers=headers)
        assert r.status_code == 200 and 1 in r.json()["completed_days"]

        r = client.get("/api/v1/quizzes?limit=5")
        assert r.status_code == 200 and len(r.json()["questions"]) == 5

        r = client.post("/api/v1/quizzes/submit", headers=headers, json={"category": "All", "score": 4, "total_questions": 5})
        assert r.status_code == 200 and r.json()["points_earned"] == 60

        r = client.post("/api/v1/prayers", headers=headers, json={"title": "Peace and Wisdom", "details": "Praying for guidance", "status": "ongoing"})
        assert r.status_code == 200, r.text
        prayer_id = r.json()["prayer"]["id"]

        r = client.patch(f"/api/v1/prayers/{prayer_id}", headers=headers, json={"status": "answered", "testimony": "God provided clarity!"})
        assert r.status_code == 200 and r.json()["prayer"]["status"] == "answered"

        print("ALL API TESTS PASSED!")


if __name__ == "__main__":
    run_tests()
