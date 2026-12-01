import json
import re
import urllib.request
import urllib.error
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field
from app.config import settings
from app.db import get_cursor

router = APIRouter(prefix="/api/v1/ai", tags=["AI Bible Teacher"])


class ExplainVerseRequest(BaseModel):
    book_number: int = Field(..., ge=1, le=66)
    chapter: int = Field(..., ge=1)
    verse: int = Field(..., ge=1)
    version_code: str = "kjvpce"


class AskBibleRequest(BaseModel):
    question: str = Field(..., min_length=3, max_length=500)
    version_code: str = "kjvpce"


STOPWORDS = {
    "what", "does", "the", "bible", "say", "about", "who", "was", "were", "is",
    "are", "mean", "meaning", "explain", "difference", "between", "and", "or",
    "in", "on", "of", "to", "for", "with", "how", "can", "i", "we", "a", "an",
    "verse", "scripture", "teach", "jesus", "god",
}

REF_PATTERN = re.compile(r"\b([1-3]?\s?[A-Za-z]+)\s+(\d+):(\d+)\b")


def _call_openai(system_prompt: str, user_prompt: str) -> str | None:
    if not settings.OPENAI_API_KEY:
        return None
    payload = {
        "model": settings.OPENAI_MODEL,
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
        "temperature": 0.4,
        "max_tokens": 550,
    }
    req = urllib.request.Request(
        "https://api.openai.com/v1/chat/completions",
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {settings.OPENAI_API_KEY}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            return data["choices"][0]["message"]["content"]
    except (urllib.error.URLError, KeyError, IndexError, TimeoutError):
        return None


@router.post("/explain")
def explain_verse(body: ExplainVerseRequest):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT b.canonical_name, b.testament, b.book_group,
                   bv.clean_text, v.name AS version_name, v.code AS version_code
            FROM bible_verses bv
            JOIN bible_books b ON b.book_number = bv.book_number
            JOIN bible_versions v ON v.id = bv.version_id
            WHERE v.code = %s AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
            """,
            (body.version_code.lower(), body.book_number, body.chapter, body.verse),
        )
        primary = cur.fetchone()
        if not primary:
            raise HTTPException(status_code=404, detail="Verse not found")

        # Grab surrounding context (prev/next verse)
        cur.execute(
            """
            SELECT bv.verse, bv.clean_text
            FROM bible_verses bv
            JOIN bible_versions v ON v.id = bv.version_id
            WHERE v.code = %s AND bv.book_number = %s AND bv.chapter = %s
              AND bv.verse BETWEEN %s AND %s
            ORDER BY bv.verse
            """,
            (body.version_code.lower(), body.book_number, body.chapter, max(1, body.verse - 1), body.verse + 1),
        )
        context_verses = [dict(r) for r in cur.fetchall()]

        # Grab English comparison (e.g., NET / WEB / ASV)
        cur.execute(
            """
            SELECT v.code, v.name, bv.clean_text
            FROM bible_verses bv
            JOIN bible_versions v ON v.id = bv.version_id
            WHERE v.language_code = 'en'
              AND v.code IN ('kjvpce', 'web', 'net', 'asv')
              AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
            ORDER BY v.code
            """,
            (body.book_number, body.chapter, body.verse),
        )
        comparisons = [dict(r) for r in cur.fetchall()]

    ref = f"{primary['canonical_name']} {body.chapter}:{body.verse}"
    ai_text = _call_openai(
        "You are Verityra Bible's grounded AI Bible Teacher. Distinguish clearly between direct scripture quotation, historical/literary context, and practical Christian application across denominations.",
        f"Explain {ref} ({primary['version_name']}): \"{primary['clean_text']}\". Context verses: {context_verses}. Provide: 1) Summary, 2) Context, 3) Practical Application.",
    )

    if ai_text:
        return {
            "reference": ref,
            "verse_text": primary["clean_text"],
            "mode": "llm",
            "explanation": ai_text,
            "comparisons": comparisons,
            "context_verses": context_verses,
        }

    # Scripture-grounded deterministic explanation (works offline / without API key)
    testament_label = "Old Testament" if primary["testament"] == "OT" else "New Testament"
    explanation = (
        f"**Scripture ({primary['version_name']})**\n"
        f"\"{primary['clean_text']}\"\n\n"
        f"**Biblical & Literary Context**\n"
        f"{ref} is found in the {testament_label} ({primary['book_group']}). "
        f"Reading it alongside its immediate surrounding verses helps preserve the author's intended flow of thought.\n\n"
        f"**Translation Comparison Insight**\n"
        f"Comparing {len(comparisons)} English translations highlights how wording choices clarify the original meaning while preserving the core truth.\n\n"
        f"**Practical Application**\n"
        f"Reflect on what this passage reveals about God's character and ask how you can live out its truth with faith, humility, and love today."
    )
    return {
        "reference": ref,
        "verse_text": primary["clean_text"],
        "mode": "scripture_grounded",
        "explanation": explanation,
        "comparisons": comparisons,
        "context_verses": context_verses,
    }


@router.post("/ask")
def ask_bible(body: AskBibleRequest):
    question = body.question.strip()
    supporting = []

    with get_cursor() as cur:
        # 1) Check if the user mentioned a specific Bible reference like "Romans 8:28"
        match = REF_PATTERN.search(question)
        if match:
            book_hint, ch_s, v_s = match.group(1).strip(), int(match.group(2)), int(match.group(3))
            cur.execute(
                """
                SELECT bv.book_number, b.canonical_name, bv.chapter, bv.verse, bv.clean_text
                FROM bible_verses bv
                JOIN bible_books b ON b.book_number = bv.book_number
                JOIN bible_versions v ON v.id = bv.version_id
                WHERE v.code = %s
                  AND LOWER(b.canonical_name) LIKE %s
                  AND bv.chapter = %s AND bv.verse = %s
                LIMIT 3
                """,
                (body.version_code.lower(), f"{book_hint.lower()}%", ch_s, v_s),
            )
            supporting.extend([dict(r) for r in cur.fetchall()])

        # 2) Extract meaningful keywords and search bible_db
        words = [
            re.sub(r"[^a-zA-Z0-9']", "", w).lower()
            for w in question.split()
        ]
        keywords = [w for w in words if len(w) >= 3 and w not in STOPWORDS]

        if keywords and len(supporting) < 6:
            query_str = " ".join(keywords[:5])
            cur.execute(
                """
                SELECT bv.book_number, b.canonical_name, bv.chapter, bv.verse, bv.clean_text
                FROM bible_verses bv
                JOIN bible_books b ON b.book_number = bv.book_number
                JOIN bible_versions v ON v.id = bv.version_id
                WHERE v.code = %s
                  AND bv.search_vector @@ to_tsquery('simple', %s)
                ORDER BY bv.book_number, bv.chapter, bv.verse
                LIMIT %s
                """,
                (body.version_code.lower(), " | ".join(keywords[:5]), 6 - len(supporting)),
            )
            supporting.extend([dict(r) for r in cur.fetchall()])

    formatted_refs = [
        {
            "reference": f"{s['canonical_name']} {s['chapter']}:{s['verse']}",
            "book_number": s["book_number"],
            "chapter": s["chapter"],
            "verse": s["verse"],
            "text": s["clean_text"],
        }
        for s in supporting
    ]

    refs_summary = "\n".join(f"- {r['reference']}: \"{r['text']}\"" for r in formatted_refs)
    ai_answer = _call_openai(
        "You are Verityra Bible's AI Bible Teacher. Answer warmly, clearly, and biblically, citing the provided scripture references. Note where different Christian traditions may emphasize different aspects.",
        f"Question: {question}\n\nRelevant Scriptures from database:\n{refs_summary}",
    )

    if ai_answer:
        return {
            "question": question,
            "mode": "llm",
            "answer": ai_answer,
            "supporting_verses": formatted_refs,
        }

    if formatted_refs:
        # Build themed study + translation comparison for the top passage
        top = formatted_refs[0]
        with get_cursor() as cur:
            cur.execute(
                """
                SELECT v.code, v.name, bv.clean_text
                FROM bible_verses bv
                JOIN bible_versions v ON v.id = bv.version_id
                WHERE v.code IN ('kjvpce', 'web', 'net')
                  AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
                ORDER BY v.code
                """,
                (top["book_number"], top["chapter"], top["verse"]),
            )
            top_comparisons = [dict(r) for r in cur.fetchall()]

        comp_lines = "\n".join(f"• {c['name']}: \"{c['clean_text']}\"" for c in top_comparisons)
        answer = (
            f"**Guided Bible Study**\n"
            f"Scripture speaks directly to your question across {len(formatted_refs)} key passage(s).\n\n"
            f"**1. Core Biblical Principle ({top['reference']})**\n"
            f"\"{top['text']}\"\n\n"
            f"**2. Translation Comparison ({top['reference']})**\n"
            f"{comp_lines}\n\n"
            f"**3. Reflection & Application**\n"
            f"Read each supporting verse below in its chapter context and ask God for grace to apply this wisdom in your daily relationships and walk."
        )
    else:
        answer = (
            "I couldn't find an exact keyword match in the selected translation for that phrasing. "
            "Try asking with a specific topic word (e.g., 'forgiveness', 'wisdom', 'prayer', 'difficult', 'patience') "
            "or a reference like 'Romans 8:28'."
        )

    return {
        "question": question,
        "mode": "scripture_grounded",
        "answer": answer,
        "supporting_verses": formatted_refs,
    }


class SermonBuilderRequest(BaseModel):
    topic: str = Field(..., min_length=3, max_length=200)
    version_code: str = "kjvpce"


@router.post("/sermon-builder")
def build_sermon_outline(body: SermonBuilderRequest):
    topic = body.topic.strip()
    words = [re.sub(r"[^a-zA-Z0-9']", "", w).lower() for w in topic.split()]
    keywords = [w for w in words if len(w) >= 3 and w not in STOPWORDS] or ["faith"]

    with get_cursor() as cur:
        cur.execute(
            """
            SELECT bv.book_number, b.canonical_name, bv.chapter, bv.verse, bv.clean_text
            FROM bible_verses bv
            JOIN bible_books b ON b.book_number = bv.book_number
            JOIN bible_versions v ON v.id = bv.version_id
            WHERE v.code = %s
              AND bv.search_vector @@ to_tsquery('simple', %s)
            ORDER BY bv.book_number, bv.chapter, bv.verse
            LIMIT 10
            """,
            (body.version_code.lower(), " | ".join(keywords[:4])),
        )
        verses = [dict(r) for r in cur.fetchall()]

    formatted = [
        {
            "reference": f"{v['canonical_name']} {v['chapter']}:{v['verse']}",
            "book_number": v["book_number"],
            "chapter": v["chapter"],
            "verse": v["verse"],
            "text": v["clean_text"],
        }
        for v in verses
    ]
    key_ref = formatted[0]["reference"] if formatted else "Psalm 119:105"

    return {
        "title": f"Walking in God's Truth: {topic.title()}",
        "key_scripture": key_ref,
        "supporting_verses": formatted,
        "outline": [
            {"point": "1. The Biblical Foundation", "detail": f"Examine what Scripture teaches about {topic} starting from {key_ref}."},
            {"point": "2. Christ-Centered Perspective", "detail": "See how Jesus' life and teaching fulfill and illuminate this truth."},
            {"point": "3. Practical Daily Living", "detail": f"Identify concrete steps believers can take this week to live out {topic}."},
        ],
        "discussion_questions": [
            f"What stands out to you most from {key_ref}?",
            f"What challenges make practicing {topic} difficult in daily life?",
            "How can our group pray for and encourage one another in this area this week?",
        ],
        "closing_prayer": f"Father, write Your truth concerning {topic} upon our hearts and empower us by Your Spirit to live it out daily. Amen.",
    }
