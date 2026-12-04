from datetime import date, timedelta
import json
import secrets
import string
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from app.auth import create_token, get_current_user, get_optional_user, hash_password, verify_password
from app.db import get_cursor

router = APIRouter(prefix="/api/v1", tags=["User & Spiritual Growth"])


# --- Auth ---
class RegisterRequest(BaseModel):
    email: str = Field(..., min_length=4)
    display_name: str = Field(..., min_length=2, max_length=120)
    password: str = Field(..., min_length=6)


class LoginRequest(BaseModel):
    email: str
    password: str


@router.post("/auth/register")
def register(body: RegisterRequest):
    email = body.email.strip().lower()
    pw_hash = hash_password(body.password)
    with get_cursor() as cur:
        cur.execute("SELECT id FROM users WHERE email = %s", (email,))
        if cur.fetchone():
            raise HTTPException(status_code=409, detail="Email already registered")
        cur.execute(
            """
            INSERT INTO users (email, display_name, password_hash)
            VALUES (%s, %s, %s)
            RETURNING id, email, display_name, preferred_version_code, streak_days, points, verses_learned, is_premium
            """,
            (email, body.display_name.strip(), pw_hash),
        )
        user = dict(cur.fetchone())
    token = create_token(user["id"], user["email"])
    return {"token": token, "user": user}


def _touch_user_streak(cur, user_id: int) -> dict:
    today = date.today()
    cur.execute(
        "SELECT id, email, display_name, preferred_version_code, streak_days, last_active_date, created_at::date AS created_date, points, verses_learned, church_name, is_premium FROM users WHERE id = %s",
        (user_id,),
    )
    row = cur.fetchone()
    last_date = row["last_active_date"] or row["created_date"]
    streak = row["streak_days"]
    if last_date != today:
        if last_date == today - timedelta(days=1):
            streak += 1
        else:
            streak = 1
        cur.execute(
            "UPDATE users SET streak_days = %s, last_active_date = %s WHERE id = %s",
            (streak, today, user_id),
        )
    elif row["last_active_date"] is None:
        cur.execute("UPDATE users SET last_active_date = %s WHERE id = %s", (today, user_id))
    return {
        "id": row["id"],
        "email": row["email"],
        "display_name": row["display_name"],
        "preferred_version_code": row["preferred_version_code"],
        "streak_days": streak,
        "points": row["points"],
        "verses_learned": row["verses_learned"],
        "church_name": row["church_name"],
        "is_premium": row["is_premium"],
    }


@router.post("/auth/login")
def login(body: LoginRequest):
    email = body.email.strip().lower()
    with get_cursor() as cur:
        cur.execute("SELECT id, password_hash FROM users WHERE email = %s", (email,))
        row = cur.fetchone()
        if not row or not verify_password(body.password, row["password_hash"]):
            raise HTTPException(status_code=401, detail="Invalid email or password")
        user = _touch_user_streak(cur, row["id"])
    token = create_token(user["id"], user["email"])
    return {"token": token, "user": user}


@router.get("/auth/me")
def me(user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        updated = _touch_user_streak(cur, user["id"])
    return {"user": updated}


# --- Bookmarks & Highlights ---
class BookmarkRequest(BaseModel):
    version_code: str = "kjvpce"
    book_number: int = Field(..., ge=1, le=66)
    chapter: int = Field(..., ge=1)
    verse: int = Field(..., ge=1)
    highlight_color: str | None = None


@router.get("/bookmarks")
def list_bookmarks(user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT ub.id, ub.version_code, ub.book_number, b.canonical_name,
                   ub.chapter, ub.verse, ub.highlight_color, ub.created_at,
                   bv.clean_text AS verse_text
            FROM user_bookmarks ub
            JOIN bible_books b ON b.book_number = ub.book_number
            LEFT JOIN bible_versions v ON v.code = ub.version_code
            LEFT JOIN bible_verses bv ON bv.version_id = v.id
                AND bv.book_number = ub.book_number AND bv.chapter = ub.chapter AND bv.verse = ub.verse
            WHERE ub.user_id = %s
            ORDER BY ub.created_at DESC
            """,
            (user["id"],),
        )
        return {"bookmarks": [dict(r) for r in cur.fetchall()]}


@router.post("/bookmarks")
def upsert_bookmark(body: BookmarkRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO user_bookmarks (user_id, version_code, book_number, chapter, verse, highlight_color)
            VALUES (%s, %s, %s, %s, %s, %s)
            ON CONFLICT (user_id, book_number, chapter, verse) DO UPDATE SET
                version_code = EXCLUDED.version_code,
                highlight_color = EXCLUDED.highlight_color
            RETURNING id, version_code, book_number, chapter, verse, highlight_color, created_at
            """,
            (user["id"], body.version_code.lower(), body.book_number, body.chapter, body.verse, body.highlight_color),
        )
        return {"bookmark": dict(cur.fetchone())}


@router.delete("/bookmarks/{bookmark_id}")
def delete_bookmark(bookmark_id: int, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute("DELETE FROM user_bookmarks WHERE id = %s AND user_id = %s RETURNING id", (bookmark_id, user["id"]))
        if not cur.fetchone():
            raise HTTPException(status_code=404, detail="Bookmark not found")
        return {"deleted": True}


# --- Notes ---
class NoteRequest(BaseModel):
    version_code: str = "kjvpce"
    book_number: int = Field(..., ge=1, le=66)
    chapter: int = Field(..., ge=1)
    verse: int = Field(..., ge=1)
    title: str | None = None
    content: str = Field(..., min_length=1)


@router.get("/notes")
def list_notes(user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT n.id, n.version_code, n.book_number, b.canonical_name,
                   n.chapter, n.verse, n.title, n.content, n.created_at, n.updated_at
            FROM user_notes n
            JOIN bible_books b ON b.book_number = n.book_number
            WHERE n.user_id = %s
            ORDER BY n.updated_at DESC
            """,
            (user["id"],),
        )
        return {"notes": [dict(r) for r in cur.fetchall()]}


@router.post("/notes")
def create_note(body: NoteRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO user_notes (user_id, version_code, book_number, chapter, verse, title, content)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            RETURNING id, version_code, book_number, chapter, verse, title, content, created_at, updated_at
            """,
            (user["id"], body.version_code.lower(), body.book_number, body.chapter, body.verse, body.title, body.content),
        )
        return {"note": dict(cur.fetchone())}


# --- Reading Plans ---
@router.get("/reading-plans")
def list_reading_plans(user: dict | None = Depends(get_optional_user)):
    with get_cursor() as cur:
        cur.execute("SELECT id, slug, title, description, duration_days, category, is_premium FROM reading_plans ORDER BY duration_days")
        plans = [dict(r) for r in cur.fetchall()]
        progress_map = {}
        if user:
            cur.execute("SELECT plan_id, completed_days FROM user_reading_progress WHERE user_id = %s", (user["id"],))
            for r in cur.fetchall():
                progress_map[r["plan_id"]] = r["completed_days"] or []
        for p in plans:
            p["completed_days"] = progress_map.get(p["id"], [])
        return {"plans": plans}


@router.get("/reading-plans/{plan_id}")
def get_reading_plan_detail(plan_id: int, user: dict | None = Depends(get_optional_user)):
    with get_cursor() as cur:
        cur.execute("SELECT id, slug, title, description, duration_days, category, is_premium FROM reading_plans WHERE id = %s", (plan_id,))
        plan = cur.fetchone()
        if not plan:
            raise HTTPException(status_code=404, detail="Reading plan not found")
        cur.execute(
            """
            SELECT d.day_number, d.title, d.book_number, b.canonical_name,
                   d.start_chapter, d.end_chapter, d.devotional_note
            FROM reading_plan_days d
            JOIN bible_books b ON b.book_number = d.book_number
            WHERE d.plan_id = %s
            ORDER BY d.day_number
            """,
            (plan_id,),
        )
        days = [dict(r) for r in cur.fetchall()]
        completed_days = []
        if user:
            cur.execute("SELECT completed_days FROM user_reading_progress WHERE user_id = %s AND plan_id = %s", (user["id"], plan_id))
            prog = cur.fetchone()
            if prog:
                completed_days = prog["completed_days"] or []
        return {"plan": dict(plan), "days": days, "completed_days": completed_days}


@router.post("/reading-plans/{plan_id}/days/{day_number}/toggle")
def toggle_plan_day(plan_id: int, day_number: int, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute("SELECT completed_days FROM user_reading_progress WHERE user_id = %s AND plan_id = %s", (user["id"], plan_id))
        row = cur.fetchone()
        days = list(row["completed_days"]) if row and row["completed_days"] else []
        if day_number in days:
            days.remove(day_number)
        else:
            days.append(day_number)
            days.sort()
            cur.execute("UPDATE users SET points = points + 10 WHERE id = %s", (user["id"],))
        cur.execute(
            """
            INSERT INTO user_reading_progress (user_id, plan_id, completed_days)
            VALUES (%s, %s, %s)
            ON CONFLICT (user_id, plan_id) DO UPDATE SET
                completed_days = EXCLUDED.completed_days,
                updated_at = NOW()
            """,
            (user["id"], plan_id, days),
        )
        return {"plan_id": plan_id, "completed_days": days}


# --- Quizzes ---
@router.get("/quizzes")
def get_quiz_questions(
    category: str | None = Query(None),
    limit: int = Query(10, ge=1, le=25),
    user: dict | None = Depends(get_optional_user),
):
    with get_cursor() as cur:
        cat_filter = ""
        cat_params: list = []
        if category and category != "All":
            cat_filter = "WHERE category = %s"
            cat_params.append(category)

        cur.execute(f"SELECT COUNT(*) AS cnt FROM quiz_questions {cat_filter}", cat_params)
        total_bank = cur.fetchone()["cnt"]
        cur.execute("SELECT COUNT(*) AS cnt FROM quiz_questions")
        overall_total = cur.fetchone()["cnt"]

        if user is None:
            # Guest users get only a small repeating sample (4 questions from a tiny 6-question pool)
            guest_limit = min(limit, 4)
            cur.execute(
                f"""
                WITH guest_pool AS (
                    SELECT id, category, difficulty, question, options, correct_index, reference, explanation
                    FROM quiz_questions
                    {cat_filter}
                    ORDER BY id ASC
                    LIMIT 6
                )
                SELECT * FROM guest_pool ORDER BY RANDOM() LIMIT %s
                """,
                [*cat_params, guest_limit],
            )
            questions = [dict(r) for r in cur.fetchall()]
            return {
                "questions": questions,
                "is_guest": True,
                "total_bank": total_bank,
                "remaining_unseen": 0,
                "message": f"Guest mode: limited to 4 sample questions with repetition. Create a free account to unlock all {overall_total:,} questions without repetition!",
            }

        # Signed-in user: serve unseen questions without repetition
        and_cat = "AND q.category = %s" if (category and category != "All") else ""
        unseen_params = [user["id"], *cat_params]
        cur.execute(
            f"""
            SELECT q.id, q.category, q.difficulty, q.question, q.options, q.correct_index, q.reference, q.explanation
            FROM quiz_questions q
            LEFT JOIN user_seen_questions usq
              ON usq.question_id = q.id AND usq.user_id = %s
            WHERE usq.question_id IS NULL {and_cat}
            ORDER BY RANDOM()
            LIMIT %s
            """,
            [*unseen_params, limit],
        )
        questions = [dict(r) for r in cur.fetchall()]

        # If user exhausted all unseen questions in this category, reset seen history for this category
        if not questions and total_bank > 0:
            if category and category != "All":
                cur.execute(
                    "DELETE FROM user_seen_questions WHERE user_id = %s AND question_id IN (SELECT id FROM quiz_questions WHERE category = %s)",
                    (user["id"], category),
                )
            else:
                cur.execute("DELETE FROM user_seen_questions WHERE user_id = %s", (user["id"],))
            cur.execute(
                f"""
                SELECT q.id, q.category, q.difficulty, q.question, q.options, q.correct_index, q.reference, q.explanation
                FROM quiz_questions q
                {cat_filter}
                ORDER BY RANDOM()
                LIMIT %s
                """,
                [*cat_params, limit],
            )
            questions = [dict(r) for r in cur.fetchall()]

        if questions:
            execute_values_sql = "INSERT INTO user_seen_questions (user_id, question_id) VALUES " + ",".join(
                "(%s, %s)" for _ in questions
            ) + " ON CONFLICT (user_id, question_id) DO NOTHING"
            flat_params = []
            for q in questions:
                flat_params.extend([user["id"], q["id"]])
            cur.execute(execute_values_sql, flat_params)

        cur.execute(
            f"""
            SELECT COUNT(*) AS rem
            FROM quiz_questions q
            LEFT JOIN user_seen_questions usq ON usq.question_id = q.id AND usq.user_id = %s
            WHERE usq.question_id IS NULL {and_cat}
            """,
            unseen_params,
        )
        remaining_unseen = cur.fetchone()["rem"]

        return {
            "questions": questions,
            "is_guest": False,
            "total_bank": total_bank,
            "remaining_unseen": remaining_unseen,
            "message": None,
        }


class QuizSubmitRequest(BaseModel):
    category: str = "All"
    score: int = Field(..., ge=0)
    total_questions: int = Field(..., ge=1)
    is_timed: bool = False
    easy_correct: int = Field(0, ge=0)
    medium_correct: int = Field(0, ge=0)
    hard_correct: int = Field(0, ge=0)


class ChurchUpdateRequest(BaseModel):
    church_name: str = Field(..., min_length=2, max_length=160)


class MultiplayerCreateRequest(BaseModel):
    category: str = "All"


class MultiplayerSubmitRequest(BaseModel):
    score: int = Field(..., ge=0)


def _compute_level(points: float) -> dict:
    tiers = [
        (1, "Seeker", 0, 50),
        (2, "Believer", 50, 100),
        (3, "Disciple", 100, 200),
        (4, "Watchman", 200, 350),
        (5, "Berean Scholar", 350, 550),
        (6, "Word Steward", 550, 800),
        (7, "Faith Builder", 800, 1100),
        (8, "Kingdom Ambassador", 1100, 1500),
        (9, "Elder in the Word", 1500, 2000),
        (10, "Bible Champion", 2000, 2000),
    ]
    current = tiers[0]
    for t in tiers:
        if points >= t[2]:
            current = t
    return {
        "level": current[0],
        "title": current[1],
        "min_points": current[2],
        "next_level_points": current[3],
    }


def _award_badge(cur, user_id: int, code: str, name: str, desc: str) -> dict | None:
    cur.execute(
        """
        INSERT INTO user_badges (user_id, badge_code, badge_name, badge_description)
        VALUES (%s, %s, %s, %s)
        ON CONFLICT (user_id, badge_code) DO NOTHING
        RETURNING badge_code, badge_name, badge_description
        """,
        (user_id, code, name, desc),
    )
    row = cur.fetchone()
    return dict(row) if row else None


@router.post("/quizzes/submit")
def submit_quiz(body: QuizSubmitRequest, user: dict = Depends(get_current_user)):
    if body.is_timed:
        points_earned = float(body.score * 5)
    elif (body.easy_correct + body.medium_correct + body.hard_correct) > 0:
        points_earned = round(
            body.easy_correct * 1.0 + body.medium_correct * 1.5 + body.hard_correct * 2.0,
            1,
        )
    else:
        points_earned = round(body.score * 1.5, 1)
    newly_earned = []

    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO quiz_attempts (user_id, category, score, total_questions, points_earned, is_timed)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING id, created_at
            """,
            (user["id"], body.category, body.score, body.total_questions, points_earned, body.is_timed),
        )
        attempt = dict(cur.fetchone())
        cur.execute("UPDATE users SET points = points + %s WHERE id = %s RETURNING points", (points_earned, user["id"]))
        new_points = cur.fetchone()["points"]

        for b in (
            _award_badge(cur, user["id"], "first_quiz", "First Step", "Completed your first Bible Challenge"),
            _award_badge(cur, user["id"], "perfect_round", "Sharp Sword", "Scored 100% on a Bible Challenge") if body.score == body.total_questions else None,
            _award_badge(cur, user["id"], "speed_runner", "Lightning Berean", "Completed a Timed Bible Challenge") if body.is_timed else None,
            _award_badge(cur, user["id"], "point_century", "Century Steward", "Earned 100+ total points") if new_points >= 100 else None,
            _award_badge(cur, user["id"], "point_500", "Faithful Scholar", "Earned 500+ total points") if new_points >= 500 else None,
        ):
            if b:
                newly_earned.append(b)

    return {
        "attempt_id": attempt["id"],
        "points_earned": points_earned,
        "total_points": new_points,
        "level": _compute_level(new_points),
        "newly_earned_badges": newly_earned,
    }


class VersesLearnedRequest(BaseModel):
    count: int = Field(..., ge=1, le=200)


@router.post("/profile/verses-learned")
def add_verses_learned(body: VersesLearnedRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            "UPDATE users SET verses_learned = verses_learned + %s WHERE id = %s RETURNING verses_learned",
            (body.count, user["id"]),
        )
        new_count = cur.fetchone()["verses_learned"]
    return {"verses_learned": new_count}


@router.get("/profile/progression")
def get_progression(user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            "SELECT badge_code, badge_name, badge_description, earned_at FROM user_badges WHERE user_id = %s ORDER BY earned_at DESC",
            (user["id"],),
        )
        badges = [dict(r) for r in cur.fetchall()]
    return {
        "points": user["points"],
        "level": _compute_level(user["points"]),
        "church_name": user.get("church_name"),
        "badges": badges,
    }


@router.post("/auth/church")
def update_church(body: ChurchUpdateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            "UPDATE users SET church_name = %s WHERE id = %s RETURNING church_name",
            (body.church_name.strip(), user["id"]),
        )
        row = cur.fetchone()
    return {"church_name": row["church_name"]}


@router.get("/leaderboard")
def get_leaderboard(scope: str = Query("all", pattern="^(all|weekly|church)$")):
    with get_cursor() as cur:
        if scope == "weekly":
            cur.execute(
                """
                SELECT u.id, u.display_name, u.church_name, u.points,
                       COALESCE(SUM(qa.points_earned), 0) AS weekly_points
                FROM users u
                LEFT JOIN quiz_attempts qa
                  ON qa.user_id = u.id AND qa.created_at >= DATE_TRUNC('week', NOW())
                GROUP BY u.id
                ORDER BY weekly_points DESC, u.points DESC, u.id ASC
                LIMIT 10
                """
            )
            entries = []
            for idx, r in enumerate(cur.fetchall(), start=1):
                d = dict(r)
                d["rank"] = idx
                d["score_value"] = d["weekly_points"]
                d["level"] = _compute_level(d["points"])
                entries.append(d)
            return {"scope": "weekly", "entries": entries}

        if scope == "church":
            cur.execute(
                """
                SELECT COALESCE(NULLIF(TRIM(church_name), ''), 'Independent Believers') AS church_name,
                       COUNT(*) AS member_count,
                       SUM(points) AS total_points
                FROM users
                GROUP BY 1
                ORDER BY total_points DESC
                LIMIT 10
                """
            )
            entries = []
            for idx, r in enumerate(cur.fetchall(), start=1):
                d = dict(r)
                d["rank"] = idx
                d["score_value"] = d["total_points"]
                entries.append(d)
            return {"scope": "church", "entries": entries}

        cur.execute(
            """
            SELECT u.id, u.display_name, u.church_name, u.points,
                   COUNT(ub.id) AS badges_count
            FROM users u
            LEFT JOIN user_badges ub ON ub.user_id = u.id
            GROUP BY u.id
            ORDER BY u.points DESC, u.id ASC
            LIMIT 10
            """
        )
        entries = []
        for idx, r in enumerate(cur.fetchall(), start=1):
            d = dict(r)
            d["rank"] = idx
            d["score_value"] = d["points"]
            d["level"] = _compute_level(d["points"])
            entries.append(d)
        return {"scope": "all", "entries": entries}


# --- Multiplayer Competitions ---
@router.post("/multiplayer/create")
def create_multiplayer_match(body: MultiplayerCreateRequest, user: dict = Depends(get_current_user)):
    code = "".join(secrets.choice(string.ascii_uppercase + string.digits) for _ in range(6))
    with get_cursor() as cur:
        if body.category and body.category != "All":
            cur.execute(
                "SELECT id, category, difficulty, question, options, correct_index, reference, explanation FROM quiz_questions WHERE category = %s ORDER BY RANDOM() LIMIT 5",
                (body.category,),
            )
        else:
            cur.execute(
                "SELECT id, category, difficulty, question, options, correct_index, reference, explanation FROM quiz_questions ORDER BY RANDOM() LIMIT 5"
            )
        questions = [dict(r) for r in cur.fetchall()]
        q_ids = [q["id"] for q in questions]
        cur.execute(
            """
            INSERT INTO multiplayer_matches (match_code, host_user_id, category, question_ids, status)
            VALUES (%s, %s, %s, %s, 'open')
            RETURNING id, match_code, category, status, created_at
            """,
            (code, user["id"], body.category, json.dumps(q_ids)),
        )
        match = dict(cur.fetchone())
    return {"match": match, "questions": questions}


@router.get("/multiplayer/open")
def list_open_matches(user: dict | None = Depends(get_optional_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT m.match_code, m.category, m.status, m.created_at, m.host_user_id,
                   u.display_name AS host_name, u.church_name AS host_church
            FROM multiplayer_matches m
            JOIN users u ON u.id = m.host_user_id
            WHERE m.status IN ('open', 'active')
            ORDER BY m.created_at DESC
            LIMIT 20
            """
        )
        matches = []
        for r in cur.fetchall():
            d = dict(r)
            d["is_host"] = user is not None and d["host_user_id"] == user["id"]
            matches.append(d)
        return {"matches": matches}


@router.delete("/multiplayer/{match_code}")
def delete_multiplayer_match(match_code: str, user: dict = Depends(get_current_user)):
    code = match_code.strip().upper()
    with get_cursor() as cur:
        cur.execute(
            "DELETE FROM multiplayer_matches WHERE match_code = %s AND host_user_id = %s RETURNING id",
            (code, user["id"]),
        )
        if not cur.fetchone():
            raise HTTPException(status_code=404, detail="Match not found or not owned by you")
        return {"deleted": True, "match_code": code}


@router.post("/multiplayer/{match_code}/join")
def join_multiplayer_match(match_code: str, user: dict = Depends(get_current_user)):
    code = match_code.strip().upper()
    with get_cursor() as cur:
        cur.execute("SELECT * FROM multiplayer_matches WHERE match_code = %s", (code,))
        match = cur.fetchone()
        if not match:
            raise HTTPException(status_code=404, detail="Match not found")
        if match["host_user_id"] != user["id"] and match["guest_user_id"] is None:
            cur.execute(
                "UPDATE multiplayer_matches SET guest_user_id = %s, status = 'active' WHERE id = %s",
                (user["id"], match["id"]),
            )
        q_ids = match["question_ids"]
        cur.execute(
            "SELECT id, category, difficulty, question, options, correct_index, reference, explanation FROM quiz_questions WHERE id = ANY(%s)",
            (q_ids,),
        )
        questions = [dict(r) for r in cur.fetchall()]
    return {"match_code": code, "category": match["category"], "questions": questions}


@router.post("/multiplayer/{match_code}/submit")
def submit_multiplayer_score(match_code: str, body: MultiplayerSubmitRequest, user: dict = Depends(get_current_user)):
    code = match_code.strip().upper()
    points_earned = body.score * 20
    with get_cursor() as cur:
        cur.execute("SELECT * FROM multiplayer_matches WHERE match_code = %s", (code,))
        match = cur.fetchone()
        if not match:
            raise HTTPException(status_code=404, detail="Match not found")
        if match["host_user_id"] == user["id"]:
            cur.execute("UPDATE multiplayer_matches SET host_score = %s WHERE id = %s", (body.score, match["id"]))
        else:
            cur.execute("UPDATE multiplayer_matches SET guest_user_id = COALESCE(guest_user_id, %s), guest_score = %s WHERE id = %s", (user["id"], body.score, match["id"]))
        cur.execute("SELECT host_score, guest_score FROM multiplayer_matches WHERE id = %s", (match["id"],))
        scores = cur.fetchone()
        if scores["host_score"] is not None and scores["guest_score"] is not None:
            cur.execute("UPDATE multiplayer_matches SET status = 'completed' WHERE id = %s", (match["id"],))
        cur.execute("UPDATE users SET points = points + %s WHERE id = %s RETURNING points", (points_earned, user["id"]))
        new_points = cur.fetchone()["points"]
        _award_badge(cur, user["id"], "multiplayer_winner", "Fellowship Challenger", "Competed in a Multiplayer Bible Match")
    return {
        "match_code": code,
        "points_earned": points_earned,
        "total_points": new_points,
        "host_score": scores["host_score"],
        "guest_score": scores["guest_score"],
    }


# --- Prayer Journey Tracker ---
class PrayerCreateRequest(BaseModel):
    title: str = Field(..., min_length=2, max_length=200)
    details: str | None = None
    status: str = Field("ongoing", pattern="^(ongoing|answered|awaiting)$")


class PrayerUpdateRequest(BaseModel):
    status: str = Field(..., pattern="^(ongoing|answered|awaiting)$")
    testimony: str | None = None


@router.get("/prayers")
def list_prayers(user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            "SELECT id, title, details, status, testimony, created_at, updated_at FROM prayer_requests WHERE user_id = %s ORDER BY updated_at DESC",
            (user["id"],),
        )
        return {"prayers": [dict(r) for r in cur.fetchall()]}


@router.post("/prayers")
def create_prayer(body: PrayerCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO prayer_requests (user_id, title, details, status)
            VALUES (%s, %s, %s, %s)
            RETURNING id, title, details, status, testimony, created_at, updated_at
            """,
            (user["id"], body.title.strip(), body.details, body.status),
        )
        return {"prayer": dict(cur.fetchone())}


@router.patch("/prayers/{prayer_id}")
def update_prayer(prayer_id: int, body: PrayerUpdateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            UPDATE prayer_requests
            SET status = %s,
                testimony = COALESCE(%s, testimony),
                updated_at = NOW()
            WHERE id = %s AND user_id = %s
            RETURNING id, title, details, status, testimony, created_at, updated_at
            """,
            (body.status, body.testimony, prayer_id, user["id"]),
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Prayer request not found")
        return {"prayer": dict(row)}


# --- Spiritual Journal ---
class JournalCreateRequest(BaseModel):
    entry_type: str = Field(..., pattern="^(personal_prayer|testimony|lesson|reflection|prayer_request)$")
    title: str = Field(..., min_length=2, max_length=200)
    content: str = Field(..., min_length=2)


@router.get("/journal")
def list_journal(entry_type: str | None = Query(None), user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        if entry_type and entry_type != "all":
            cur.execute(
                "SELECT id, entry_type, title, content, created_at FROM spiritual_journal_entries WHERE user_id = %s AND entry_type = %s ORDER BY created_at DESC",
                (user["id"], entry_type),
            )
        else:
            cur.execute(
                "SELECT id, entry_type, title, content, created_at FROM spiritual_journal_entries WHERE user_id = %s ORDER BY created_at DESC",
                (user["id"],),
            )
        return {"entries": [dict(r) for r in cur.fetchall()]}


@router.post("/journal")
def create_journal_entry(body: JournalCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO spiritual_journal_entries (user_id, entry_type, title, content)
            VALUES (%s, %s, %s, %s)
            RETURNING id, entry_type, title, content, created_at
            """,
            (user["id"], body.entry_type, body.title.strip(), body.content.strip()),
        )
        entry = dict(cur.fetchone())
    return {"entry": entry}


@router.delete("/journal/{entry_id}")
def delete_journal_entry(entry_id: int, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute("DELETE FROM spiritual_journal_entries WHERE id = %s AND user_id = %s RETURNING id", (entry_id, user["id"]))
        if not cur.fetchone():
            raise HTTPException(status_code=404, detail="Journal entry not found")
        return {"deleted": True}
