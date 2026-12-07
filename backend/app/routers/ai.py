import json
import os
import re
import urllib.error
import urllib.request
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


class SermonBuilderRequest(BaseModel):
    topic: str = Field(..., min_length=3, max_length=200)
    version_code: str = "kjvpce"


STOPWORDS = {
    "what", "does", "the", "bible", "say", "about", "who", "was", "were", "is",
    "are", "mean", "meaning", "explain", "difference", "between", "and", "or",
    "in", "on", "of", "to", "for", "with", "how", "can", "i", "we", "a", "an",
    "verse", "scripture", "teach", "jesus", "god", "do", "you", "why", "when",
}

REF_PATTERN = re.compile(r"\b([1-3]?\s?[A-Za-z]+)\s+(\d+):(\d+)\b")

# Curated biblical study guides: (keywords, title, direct_answer, anchor_refs [(book_num, ch, v)], practical_steps)
TOPICAL_GUIDES = [
    (
        {"difficult", "enemies", "enemy", "conflict", "offend", "hurt", "toxic", "rude", "persecute"},
        "Dealing with Difficult People & Conflict",
        "Scripture acknowledges that living among flawed people will test our patience, yet calls believers to respond with Spirit-led restraint rather than retaliation. "
        "In Romans 12:18, Paul instructs us: 'If it be possible, as much as lieth in you, live peaceably with all men'—recognizing that peace requires our faithful effort, even when others remain unreasonable. "
        "Proverbs 15:1 reminds us that a gentle answer turns away wrath, while harsh words stir up anger. Jesus goes further in Matthew 5:44 by commanding us to love and pray for those who mistreat us, setting healthy boundaries without surrendering to bitterness.",
        [(45, 12, 18), (20, 15, 1), (40, 5, 44), (49, 4, 32), (59, 1, 19)],
        [
            "Pause and pray before replying when provoked (James 1:19).",
            "Choose a calm, respectful tone rather than matching hostility (Proverbs 15:1).",
            "Release bitterness through forgiveness while maintaining wise boundaries (Ephesians 4:32).",
        ],
    ),
    (
        {"grace", "mercy"},
        "Understanding Grace and Mercy",
        "While grace and mercy are closely connected in Scripture, they highlight two distinct sides of God's compassion:\n"
        "• **Mercy** is God *not* giving us the judgment and punishment our sins deserve (Titus 3:5; Lamentations 3:22).\n"
        "• **Grace** is God *freely giving* us the salvation, favor, and eternal life we could never earn (Ephesians 2:8-9).\n"
        "Together at the cross, mercy pardons our guilt and grace adopts us into God's family as His children.",
        [(49, 2, 8), (56, 3, 5), (58, 4, 16), (25, 3, 22), (45, 5, 8)],
        [
            "Approach God's throne with confidence, knowing you are welcomed by grace (Hebrews 4:16).",
            "Extend the same mercy to others that God has shown you (Luke 6:36).",
        ],
    ),
    (
        {"melchizedek"},
        "Who Was Melchizedek?",
        "Melchizedek was both the **King of Salem** (ancient Jerusalem) and a **Priest of God Most High** who met Abraham after his victory over the eastern kings (Genesis 14:18-20). "
        "He brought out bread and wine, blessed Abraham, and received a tenth (tithe) from him. "
        "Centuries later, Psalm 110:4 and Hebrews 7 explain that Jesus Christ is a High Priest 'after the order of Melchizedek'—meaning Christ's priesthood is eternal, royal, and superior to the temporary Levitical priesthood.",
        [(1, 14, 18), (19, 110, 4), (58, 7, 1), (58, 7, 17)],
        [
            "Read Genesis 14:18-20 alongside Hebrews 7 to see how the Old Testament points forward to Christ.",
            "Rest in Jesus' eternal, unchanging priesthood as your mediator before God.",
        ],
    ),
    (
        {"forgive", "forgiveness", "forgiving", "bitterness", "resentment"},
        "Biblical Forgiveness",
        "Forgiveness in the Bible is both a command and a reflection of the Gospel. Because God has forgiven an unpayable debt in Christ, believers are called to forgive others freely from the heart (Ephesians 4:32; Colossians 3:13). "
        "When Peter asked Jesus if forgiving seven times was enough, Jesus answered 'until seventy times seven' (Matthew 18:22)—teaching that forgiveness is a posture of mercy, not a ledger. "
        "Forgiveness does not mean pretending sin didn't hurt or ignoring wise trust boundaries; it means releasing vengeance to God.",
        [(49, 4, 32), (40, 18, 21), (40, 6, 14), (51, 3, 13), (62, 1, 9)],
        [
            "Name the hurt honestly before God in prayer and choose to release resentment.",
            "Pray for God's healing for yourself and grace for the person who wronged you.",
        ],
    ),
    (
        {"anxiety", "anxious", "worry", "worried", "fear", "afraid", "stress", "peace"},
        "Overcoming Anxiety, Worry & Fear",
        "Scripture never mocks human worry; instead, it invites us to trade anxious burdens for God's faithful care. "
        "In Philippians 4:6-7, Paul gives a clear pattern: instead of spiraling in anxiety, bring every concern to God with prayer and thanksgiving, and His peace will guard your heart and mind. "
        "In Matthew 6:25-34, Jesus points to the birds and wildflowers to remind us that our Heavenly Father already knows what we need.",
        [(50, 4, 6), (50, 4, 7), (60, 5, 7), (40, 6, 33), (23, 41, 10)],
        [
            "Turn each anxious thought into a specific spoken prayer (1 Peter 5:7).",
            "Anchor your mind on God's promises rather than worst-case scenarios (Isaiah 41:10).",
        ],
    ),
    (
        {"pray", "prayer", "praying", "fasting"},
        "How to Pray According to Scripture",
        "Prayer is personal communion with our Heavenly Father—not a performance to impress people (Matthew 6:6). "
        "In the Lord's Prayer (Matthew 6:9-13), Jesus models a balanced rhythm: honoring God's name, surrendering to His will, asking for daily needs, seeking and extending forgiveness, and praying for protection. "
        "1 John 5:14 assures us that when we pray according to God's will, He hears us.",
        [(40, 6, 6), (40, 6, 9), (50, 4, 6), (52, 5, 17), (62, 5, 14)],
        [
            "Set aside a quiet daily time and place to speak honestly with God (Matthew 6:6).",
            "Pray Scripture back to God, starting with the Psalms or the Lord's Prayer.",
        ],
    ),
    (
        {"children", "parent", "parenting", "kids", "family", "raising", "marriage", "husband", "wife"},
        "Family, Marriage & Parenting",
        "The Bible portrays the home as the primary place where faith, love, and character are nurtured. "
        "Deuteronomy 6:6-7 encourages parents to weave God's Word naturally into everyday conversation—at home, on the road, at bedtime, and in the morning. "
        "Ephesians 6:4 warns parents not to provoke their children to anger, but to bring them up with patience, instruction, and the nurture of the Lord.",
        [(20, 22, 6), (49, 6, 4), (5, 6, 7), (49, 5, 25), (51, 3, 21)],
        [
            "Model humility, apology, and prayer openly in front of your family.",
            "Share a short Bible verse or story together at meals or bedtime.",
        ],
    ),
    (
        {"money", "wealth", "tithe", "giving", "generous", "prosperity", "finance", "debt"},
        "Biblical Stewardship & Finances",
        "Scripture teaches that everything belongs to God and we are stewards of what He entrusts to us. "
        "1 Timothy 6:10 warns that the *love* of money—not money itself—is a root of many evils, while 2 Corinthians 9:7 celebrates cheerful, willing generosity. "
        "Proverbs consistently commends diligence, honesty, wise saving, and avoiding hasty debt.",
        [(54, 6, 10), (47, 9, 7), (40, 6, 33), (20, 3, 9), (58, 13, 5)],
        [
            "Practice contentment and gratitude for what God has provided today (Hebrews 13:5).",
            "Plan your giving generously and cheerfully rather than out of pressure.",
        ],
    ),
    (
        {"salvation", "saved", "born", "eternal", "gospel", "repent", "sin", "faith"},
        "Salvation & Faith in Jesus Christ",
        "At the heart of the Gospel is God's love in sending Jesus Christ to die for our sins and rise again (John 3:16; Romans 5:8). "
        "Salvation is not earned by good works or religious effort; it is received as God's gift of grace through faith in Jesus Christ (Ephesians 2:8-9; Romans 10:9).",
        [(43, 3, 16), (49, 2, 8), (45, 10, 9), (45, 8, 1), (44, 16, 31)],
        [
            "Confess Jesus as Lord and believe in your heart that God raised Him from the dead (Romans 10:9).",
            "Walk in daily fellowship with Christ through Scripture, prayer, and a local church.",
        ],
    ),
    (
        {"prodigal", "lost", "return", "backslide", "restoration"},
        "The Parable of the Prodigal Son",
        "In Luke 15:11-32, Jesus tells of a younger son who squanders his inheritance in rebellion, hits rock bottom, and decides to return home as a servant—only for his father to run out, embrace him, and restore him as a son. "
        "Meanwhile, the older brother's resentment exposes self-righteous pride. The parable reveals God's extravagant, welcoming heart toward every repentant sinner.",
        [(42, 15, 20), (42, 15, 24), (42, 15, 7), (62, 1, 9)],
        [
            "Read Luke 15:11-32 slowly and notice which brother you relate to most.",
            "Remember that no matter how far you have wandered, God welcomes genuine repentance.",
        ],
    ),
]


def _call_external_llm(system_prompt: str, user_prompt: str) -> str | None:
    groq_key = os.getenv("GROQ_API_KEY", "")
    if groq_key:
        try:
            payload = {
                "model": os.getenv("GROQ_MODEL", "llama-3.3-70b-versatile"),
                "messages": [
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt},
                ],
                "temperature": 0.4,
                "max_tokens": 600,
            }
            req = urllib.request.Request(
                "https://api.groq.com/openai/v1/chat/completions",
                data=json.dumps(payload).encode("utf-8"),
                headers={
                    "Content-Type": "application/json",
                    "Authorization": f"Bearer {groq_key}",
                    "User-Agent": "VerityraBible/1.0",
                },
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return data["choices"][0]["message"]["content"]
        except (urllib.error.URLError, KeyError, IndexError, TimeoutError):
            pass

    gemini_key = os.getenv("GEMINI_API_KEY", "")
    if gemini_key:
        try:
            url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key={gemini_key}"
            payload = {
                "contents": [{"parts": [{"text": f"{system_prompt}\n\n{user_prompt}"}]}],
                "generationConfig": {"temperature": 0.4, "maxOutputTokens": 650},
            }
            req = urllib.request.Request(
                url,
                data=json.dumps(payload).encode("utf-8"),
                headers={"Content-Type": "application/json"},
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return data["candidates"][0]["content"]["parts"][0]["text"]
        except (urllib.error.URLError, KeyError, IndexError, TimeoutError):
            pass

    if not settings.OPENAI_API_KEY:
        return None
    payload = {
        "model": settings.OPENAI_MODEL,
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
        "temperature": 0.4,
        "max_tokens": 600,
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


def _fetch_refs_from_db(cur, version_code: str, refs: list[tuple[int, int, int]]) -> list[dict]:
    out = []
    for bn, ch, v in refs:
        cur.execute(
            """
            SELECT bv.book_number,
                   COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                   b.canonical_name,
                   bv.chapter, bv.verse, bv.clean_text
            FROM bible_verses bv
            JOIN bible_books b ON b.book_number = bv.book_number
            JOIN bible_versions ver ON ver.id = bv.version_id
            LEFT JOIN bible_book_names bn ON bn.version_id = ver.id AND bn.book_number = bv.book_number
            WHERE ver.code = %s AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
            """,
            (version_code.lower(), bn, ch, v),
        )
        row = cur.fetchone()
        if row:
            out.append({
                "reference": f"{row['book_name']} {row['chapter']}:{row['verse']}",
                "book_number": row["book_number"],
                "chapter": row["chapter"],
                "verse": row["verse"],
                "text": row["clean_text"],
            })
    return out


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

        cur.execute(
            """
            SELECT v.code, v.name, bv.clean_text
            FROM bible_verses bv
            JOIN bible_versions v ON v.id = bv.version_id
            WHERE v.code IN ('kjvpce', 'niv', 'esv', 'bsb', 'nlt', 'web')
              AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
            ORDER BY v.code
            """,
            (body.book_number, body.chapter, body.verse),
        )
        comparisons = [dict(r) for r in cur.fetchall()]

    ref = f"{primary['canonical_name']} {body.chapter}:{body.verse}"
    ai_text = _call_external_llm(
        "You are Verityra Bible's grounded AI Bible Teacher. Distinguish clearly between direct scriptural quotation, historical/literary context, and practical Christian application across denominations.",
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

    testament_label = "Old Testament" if primary["testament"] == "OT" else "New Testament"
    context_summary = " ".join(f"[{cv['verse']}] {cv['clean_text']}" for cv in context_verses)
    comp_preview = "\n".join(f"• {c['name']}: \"{c['clean_text']}\"" for c in comparisons[:4])

    explanation = (
        f"**Verse ({primary['version_name']})**\n"
        f"\"{primary['clean_text']}\"\n\n"
        f"**Immediate Context ({ref})**\n"
        f"Located in the {testament_label} ({primary['book_group']}), this verse sits within:\n"
        f"{context_summary}\n\n"
        f"**How Translations Compare**\n"
        f"{comp_preview}\n\n"
        f"**Practical Application**\n"
        f"Ask what this passage reveals about God's heart and character, and look for one concrete way to obey and apply it today."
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
    words = [re.sub(r"[^a-zA-Z0-9']", "", w).lower() for w in question.split()]
    word_set = set(words)
    keywords = [w for w in words if len(w) >= 3 and w not in STOPWORDS]

    supporting: list[dict] = []
    matched_guide = None

    # Check curated theological/life guides first
    best_overlap = 0
    for guide in TOPICAL_GUIDES:
        overlap = len(word_set & guide[0])
        if overlap > best_overlap:
            best_overlap = overlap
            matched_guide = guide

    with get_cursor() as cur:
        # 1) Direct reference in question (e.g. "Romans 8:28")
        match = REF_PATTERN.search(question)
        if match:
            book_hint, ch_s, v_s = match.group(1).strip(), int(match.group(2)), int(match.group(3))
            cur.execute(
                """
                SELECT bv.book_number,
                       COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                       bv.chapter, bv.verse, bv.clean_text
                FROM bible_verses bv
                JOIN bible_books b ON b.book_number = bv.book_number
                JOIN bible_versions v ON v.id = bv.version_id
                LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = bv.book_number
                WHERE v.code = %s
                  AND LOWER(b.canonical_name) LIKE %s
                  AND bv.chapter = %s AND bv.verse = %s
                LIMIT 3
                """,
                (body.version_code.lower(), f"{book_hint.lower()}%", ch_s, v_s),
            )
            for r in cur.fetchall():
                supporting.append({
                    "reference": f"{r['book_name']} {r['chapter']}:{r['verse']}",
                    "book_number": r["book_number"],
                    "chapter": r["chapter"],
                    "verse": r["verse"],
                    "text": r["clean_text"],
                })

        # 2) If topical guide matched, fetch its anchor verses in the user's translation
        if matched_guide is not None and not supporting:
            supporting = _fetch_refs_from_db(cur, body.version_code, matched_guide[3])

        # 3) Keyword ranked full-text search fallback
        if keywords and len(supporting) < 6:
            ts_or = " | ".join(keywords[:6])
            cur.execute(
                """
                SELECT bv.book_number,
                       COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                       bv.chapter, bv.verse, bv.clean_text,
                       ts_rank_cd(bv.search_vector, to_tsquery('simple', %s)) AS rank
                FROM bible_verses bv
                JOIN bible_books b ON b.book_number = bv.book_number
                JOIN bible_versions v ON v.id = bv.version_id
                LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = bv.book_number
                WHERE v.code = %s
                  AND bv.search_vector @@ to_tsquery('simple', %s)
                ORDER BY rank DESC, bv.book_number, bv.chapter, bv.verse
                LIMIT %s
                """,
                (ts_or, body.version_code.lower(), ts_or, 6 - len(supporting)),
            )
            seen_refs = {s["reference"] for s in supporting}
            for r in cur.fetchall():
                ref = f"{r['book_name']} {r['chapter']}:{r['verse']}"
                if ref not in seen_refs:
                    seen_refs.add(ref)
                    supporting.append({
                        "reference": ref,
                        "book_number": r["book_number"],
                        "chapter": r["chapter"],
                        "verse": r["verse"],
                        "text": r["clean_text"],
                    })

        # Fetch translation comparisons for top verse
        top_comparisons = []
        if supporting:
            top = supporting[0]
            cur.execute(
                """
                SELECT v.name, bv.clean_text
                FROM bible_verses bv
                JOIN bible_versions v ON v.id = bv.version_id
                WHERE v.code IN ('kjvpce', 'bsb', 'web', 'net')
                  AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
                ORDER BY v.code
                """,
                (top["book_number"], top["chapter"], top["verse"]),
            )
            top_comparisons = [dict(r) for r in cur.fetchall()]

    refs_summary = "\n".join(f"- {r['reference']}: \"{r['text']}\"" for r in supporting)
    ai_answer = _call_external_llm(
        "You are Verityra Bible's AI Bible Teacher. Answer warmly, clearly, and biblically, citing the provided scripture references. Distinguish between direct Scripture and theological interpretation.",
        f"Question: {question}\n\nRelevant Scriptures:\n{refs_summary}",
    )

    if ai_answer:
        return {
            "question": question,
            "mode": "llm",
            "answer": ai_answer,
            "supporting_verses": supporting,
        }

    if matched_guide is not None:
        _, title, direct_answer, _, steps = matched_guide
        comp_block = "\n".join(f"• {c['name']}: \"{c['clean_text']}\"" for c in top_comparisons[:3])
        steps_block = "\n".join(f"• {s}" for s in steps)
        answer = (
            f"**{title}**\n\n"
            f"{direct_answer}\n\n"
            + (f"**Translation Comparison ({supporting[0]['reference']})**\n{comp_block}\n\n" if supporting and comp_block else "")
            + f"**Practical Steps**\n{steps_block}"
        )
    elif supporting:
        top = supporting[0]
        comp_block = "\n".join(f"• {c['name']}: \"{c['clean_text']}\"" for c in top_comparisons[:3])
        answer = (
            f"**Biblical Answer ({top['reference']})**\n"
            f"\"{top['text']}\"\n\n"
            f"Scripture addresses your question across {len(supporting)} key passage(s) below. "
            f"Reading {top['reference']} alongside the supporting verses helps connect both Old and New Testament teaching on this topic.\n\n"
            + (f"**Translation Comparison ({top['reference']})**\n{comp_block}\n\n" if comp_block else "")
            + "**Next Step**\n"
            f"Tap any supporting verse below to read its full chapter context and compare translations."
        )
    else:
        answer = (
            "I couldn't find a direct passage match for that exact phrasing. "
            "Try asking about a topic (e.g., 'forgiveness', 'anxiety', 'dealing with difficult people', 'grace vs mercy', 'prayer') "
            "or a specific reference like 'Romans 8:28'."
        )

    return {
        "question": question,
        "mode": "scripture_grounded",
        "answer": answer,
        "supporting_verses": supporting,
    }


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
