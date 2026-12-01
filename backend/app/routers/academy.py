from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from app.auth import get_current_user
from app.db import get_cursor

router = APIRouter(prefix="/api/v1/academy", tags=["Bible Academy"])


@router.get("/characters")
def list_characters():
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT slug, name, learning_experience, biography
            FROM bible_characters
            ORDER BY id
            """
        )
        return {"characters": [dict(r) for r in cur.fetchall()]}


@router.get("/characters/{slug}")
def get_character_detail(slug: str):
    with get_cursor() as cur:
        cur.execute("SELECT * FROM bible_characters WHERE slug = %s", (slug.lower(),))
        char = cur.fetchone()
        if not char:
            raise HTTPException(status_code=404, detail="Character not found")
        result = dict(char)

        cur.execute(
            """
            SELECT id, category, difficulty, question, options, correct_index, reference, explanation
            FROM quiz_questions
            WHERE category = %s
            ORDER BY id
            """,
            (f"Character:{result['name']}",),
        )
        result["quizzes"] = [dict(r) for r in cur.fetchall()]
        return result


@router.get("/timeline")
def get_timeline():
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT order_index, era, approx_date, title, description, reference, book_number, chapter
            FROM bible_timeline_events
            ORDER BY order_index
            """
        )
        return {"events": [dict(r) for r in cur.fetchall()]}


@router.get("/geography")
def get_geography():
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT slug, name, region, latitude, longitude, significance, key_events, reference, book_number, chapter
            FROM bible_geography_locations
            ORDER BY id
            """
        )
        return {"locations": [dict(r) for r in cur.fetchall()]}


class FamilyLessonCreateRequest(BaseModel):
    title: str = Field(..., min_length=2, max_length=200)
    age_group: str = Field("Ages 6-10", max_length=32)
    scripture_reference: str = Field(..., min_length=2, max_length=80)
    story_summary: str = Field(..., min_length=4)
    family_activity: str = Field(..., min_length=4)
    quiz_question: str = Field(..., min_length=4)
    quiz_answer: str = Field(..., min_length=1)


@router.get("/family-lessons")
def list_family_lessons():
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT id, title, age_group, scripture_reference, story_summary, family_activity, quiz_question, quiz_answer, created_at
            FROM family_lessons
            ORDER BY created_at DESC
            """
        )
        return {"lessons": [dict(r) for r in cur.fetchall()]}


@router.post("/family-lessons")
def create_family_lesson(body: FamilyLessonCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO family_lessons (created_by, title, age_group, scripture_reference, story_summary, family_activity, quiz_question, quiz_answer)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
            RETURNING id, title, age_group, scripture_reference, story_summary, family_activity, quiz_question, quiz_answer, created_at
            """,
            (
                user["id"],
                body.title.strip(),
                body.age_group.strip(),
                body.scripture_reference.strip(),
                body.story_summary.strip(),
                body.family_activity.strip(),
                body.quiz_question.strip(),
                body.quiz_answer.strip(),
            ),
        )
        return {"lesson": dict(cur.fetchone())}


@router.post("/weekly-refresh")
def trigger_weekly_refresh():
    from scripts.weekly_refresh import run_weekly_refresh
    with get_cursor(dict_cursor=False) as cur:
        return run_weekly_refresh(cur)
