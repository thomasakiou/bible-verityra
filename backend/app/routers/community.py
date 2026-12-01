from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from app.auth import get_current_user, get_optional_user
from app.db import get_cursor

router = APIRouter(prefix="/api/v1/community", tags=["Christian Community"])


class GroupCreateRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=160)
    group_type: str = Field("study_group", pattern="^(study_group|church_group)$")
    description: str = Field(..., min_length=4)


class PostCreateRequest(BaseModel):
    group_id: int | None = None
    post_type: str = Field(..., pattern="^(reflection|discussion|testimony|prayer_request)$")
    scripture_reference: str | None = None
    title: str = Field(..., min_length=2, max_length=200)
    content: str = Field(..., min_length=2)


class CommentCreateRequest(BaseModel):
    content: str = Field(..., min_length=1)


class ReportCreateRequest(BaseModel):
    reason: str = Field(..., min_length=2, max_length=64)
    details: str | None = None


class SessionCreateRequest(BaseModel):
    group_id: int | None = None
    title: str = Field(..., min_length=3, max_length=200)
    scripture_reference: str | None = None
    scheduled_at: str = Field(..., min_length=3, max_length=80)
    meeting_link: str | None = None


@router.get("/groups")
def list_groups(user: dict | None = Depends(get_optional_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT g.id, g.name, g.group_type, g.description, g.created_at,
                   COUNT(m.user_id) AS member_count
            FROM community_groups g
            LEFT JOIN community_group_members m ON m.group_id = g.id
            GROUP BY g.id
            ORDER BY g.created_at DESC
            """
        )
        groups = [dict(r) for r in cur.fetchall()]
        joined_ids = set()
        if user:
            cur.execute("SELECT group_id FROM community_group_members WHERE user_id = %s", (user["id"],))
            joined_ids = {r["group_id"] for r in cur.fetchall()}
        for g in groups:
            g["is_member"] = g["id"] in joined_ids
        return {"groups": groups}


@router.post("/groups")
def create_group(body: GroupCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO community_groups (name, group_type, description, created_by)
            VALUES (%s, %s, %s, %s)
            RETURNING id, name, group_type, description, created_at
            """,
            (body.name.strip(), body.group_type, body.description.strip(), user["id"]),
        )
        group = dict(cur.fetchone())
        cur.execute(
            "INSERT INTO community_group_members (group_id, user_id, role) VALUES (%s, %s, 'admin')",
            (group["id"], user["id"]),
        )
        group["member_count"] = 1
        group["is_member"] = True
        return {"group": group}


@router.post("/groups/{group_id}/join")
def join_group(group_id: int, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute("SELECT id FROM community_groups WHERE id = %s", (group_id,))
        if not cur.fetchone():
            raise HTTPException(status_code=404, detail="Group not found")
        cur.execute(
            """
            INSERT INTO community_group_members (group_id, user_id, role)
            VALUES (%s, %s, 'member')
            ON CONFLICT (group_id, user_id) DO NOTHING
            """,
            (group_id, user["id"]),
        )
        return {"joined": True, "group_id": group_id}


@router.get("/posts")
def list_posts(post_type: str | None = Query(None), group_id: int | None = Query(None)):
    with get_cursor() as cur:
        filters = ["p.is_hidden = FALSE"]
        params: list = []
        if post_type and post_type != "all":
            filters.append("p.post_type = %s")
            params.append(post_type)
        if group_id is not None:
            filters.append("p.group_id = %s")
            params.append(group_id)

        where_clause = " AND ".join(filters)
        cur.execute(
            f"""
            SELECT p.id, p.group_id, p.post_type, p.scripture_reference,
                   p.title, p.content, p.report_count, p.created_at,
                   u.display_name AS author_name, u.church_name AS author_church,
                   g.name AS group_name,
                   COUNT(c.id) AS comment_count
            FROM community_posts p
            JOIN users u ON u.id = p.user_id
            LEFT JOIN community_groups g ON g.id = p.group_id
            LEFT JOIN community_comments c ON c.post_id = p.id
            WHERE {where_clause}
            GROUP BY p.id, u.display_name, u.church_name, g.name
            ORDER BY p.created_at DESC
            LIMIT 50
            """,
            params,
        )
        return {"posts": [dict(r) for r in cur.fetchall()]}


@router.post("/posts")
def create_post(body: PostCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO community_posts (group_id, user_id, post_type, scripture_reference, title, content)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING id, group_id, post_type, scripture_reference, title, content, created_at
            """,
            (body.group_id, user["id"], body.post_type, body.scripture_reference, body.title.strip(), body.content.strip()),
        )
        return {"post": dict(cur.fetchone())}


@router.get("/posts/{post_id}/comments")
def list_comments(post_id: int):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT c.id, c.content, c.created_at, u.display_name AS author_name
            FROM community_comments c
            JOIN users u ON u.id = c.user_id
            WHERE c.post_id = %s
            ORDER BY c.created_at ASC
            """,
            (post_id,),
        )
        return {"comments": [dict(r) for r in cur.fetchall()]}


@router.post("/posts/{post_id}/comments")
def add_comment(post_id: int, body: CommentCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO community_comments (post_id, user_id, content)
            VALUES (%s, %s, %s)
            RETURNING id, content, created_at
            """,
            (post_id, user["id"], body.content.strip()),
        )
        return {"comment": dict(cur.fetchone())}


@router.post("/posts/{post_id}/report")
def report_post(post_id: int, body: ReportCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute("SELECT id FROM community_posts WHERE id = %s", (post_id,))
        if not cur.fetchone():
            raise HTTPException(status_code=404, detail="Post not found")
        cur.execute(
            """
            INSERT INTO community_reports (post_id, reporter_user_id, reason, details)
            VALUES (%s, %s, %s, %s)
            ON CONFLICT (post_id, reporter_user_id) DO NOTHING
            """,
            (post_id, user["id"], body.reason, body.details),
        )
        cur.execute(
            """
            UPDATE community_posts
            SET report_count = (SELECT COUNT(*) FROM community_reports WHERE post_id = %s),
                is_hidden = ((SELECT COUNT(*) FROM community_reports WHERE post_id = %s) >= 3)
            WHERE id = %s
            RETURNING report_count, is_hidden
            """,
            (post_id, post_id, post_id),
        )
        status_row = dict(cur.fetchone())
        return {"reported": True, **status_row}


@router.get("/sessions")
def list_study_sessions():
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT s.id, s.title, s.scripture_reference, s.scheduled_at, s.meeting_link,
                   u.display_name AS host_name, g.name AS group_name
            FROM community_study_sessions s
            JOIN users u ON u.id = s.host_user_id
            LEFT JOIN community_groups g ON g.id = s.group_id
            ORDER BY s.created_at DESC
            LIMIT 25
            """
        )
        return {"sessions": [dict(r) for r in cur.fetchall()]}


@router.post("/sessions")
def create_study_session(body: SessionCreateRequest, user: dict = Depends(get_current_user)):
    with get_cursor() as cur:
        cur.execute(
            """
            INSERT INTO community_study_sessions (group_id, host_user_id, title, scripture_reference, scheduled_at, meeting_link)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING id, title, scripture_reference, scheduled_at, meeting_link, created_at
            """,
            (body.group_id, user["id"], body.title.strip(), body.scripture_reference, body.scheduled_at.strip(), body.meeting_link),
        )
        return {"session": dict(cur.fetchone())}
