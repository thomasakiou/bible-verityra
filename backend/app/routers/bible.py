from datetime import date
from fastapi import APIRouter, HTTPException, Query
from app.db import get_cursor

router = APIRouter(prefix="/api/v1/bible", tags=["Bible"])


@router.get("/versions")
def list_versions():
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT v.id, v.code, v.name, v.language_code, v.language_name,
                   v.copyright, v.has_strongs, v.testament_scope, v.is_default,
                   COUNT(DISTINCT b.book_number) AS book_count
            FROM bible_versions v
            LEFT JOIN bible_book_names b ON b.version_id = v.id
            GROUP BY v.id
            ORDER BY v.language_name, v.is_default DESC, v.name
            """
        )
        return {"versions": [dict(r) for r in cur.fetchall()]}


@router.get("/books")
def list_books(version_code: str = Query("kjvpce")):
    with get_cursor() as cur:
        cur.execute("SELECT id, code, name, testament_scope FROM bible_versions WHERE code = %s", (version_code.lower(),))
        ver = cur.fetchone()
        if not ver:
            raise HTTPException(status_code=404, detail=f"Version '{version_code}' not found")

        cur.execute(
            """
            SELECT b.book_number,
                   b.canonical_name,
                   COALESCE(bn.localized_name, b.canonical_name) AS localized_name,
                   b.abbreviation,
                   b.testament,
                   b.book_group,
                   CASE WHEN bn.chapter_count IS NOT NULL AND bn.chapter_count > 0
                        THEN bn.chapter_count ELSE b.chapter_count END AS chapter_count,
                   (bn.book_number IS NOT NULL) AS available_in_version
            FROM bible_books b
            LEFT JOIN bible_book_names bn
              ON bn.book_number = b.book_number AND bn.version_id = %s
            ORDER BY b.book_number
            """,
            (ver["id"],),
        )
        books = [dict(r) for r in cur.fetchall()]
        return {"version": dict(ver), "books": books}


@router.get("/chapters/{version_code}/{book_number}/{chapter}")
def get_chapter(version_code: str, book_number: int, chapter: int):
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT v.id AS version_id, v.code, v.name AS version_name, v.language_code,
                   b.canonical_name, b.testament, b.chapter_count AS canonical_chapters,
                   COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                   COALESCE(NULLIF(bn.chapter_count, 0), b.chapter_count) AS total_chapters
            FROM bible_versions v
            JOIN bible_books b ON b.book_number = %s
            LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = b.book_number
            WHERE v.code = %s
            """,
            (book_number, version_code.lower()),
        )
        meta = cur.fetchone()
        if not meta:
            raise HTTPException(status_code=404, detail="Version or book not found")

        cur.execute(
            """
            SELECT verse, text, clean_text
            FROM bible_verses
            WHERE version_id = %s AND book_number = %s AND chapter = %s
            ORDER BY verse
            """,
            (meta["version_id"], book_number, chapter),
        )
        verses = [dict(r) for r in cur.fetchall()]
        if not verses:
            raise HTTPException(status_code=404, detail="Chapter not found in this version")

        return {
            "version_code": meta["code"],
            "version_name": meta["version_name"],
            "book_number": book_number,
            "book_name": meta["book_name"],
            "canonical_name": meta["canonical_name"],
            "chapter": chapter,
            "total_chapters": meta["total_chapters"],
            "verses": verses,
        }


@router.get("/compare/{book_number}/{chapter}/{verse}")
def compare_verse(
    book_number: int,
    chapter: int,
    verse: int,
    versions: str | None = Query(None, description="Comma-separated version codes; omit for all"),
):
    with get_cursor() as cur:
        cur.execute("SELECT book_number, canonical_name, testament FROM bible_books WHERE book_number = %s", (book_number,))
        book = cur.fetchone()
        if not book:
            raise HTTPException(status_code=404, detail="Book not found")

        params: list = [book_number, chapter, verse]
        version_filter = ""
        if versions:
            codes = [c.strip().lower() for c in versions.split(",") if c.strip()]
            if codes:
                version_filter = "AND v.code = ANY(%s)"
                params.append(codes)

        cur.execute(
            f"""
            SELECT v.code AS version_code,
                   v.name AS version_name,
                   v.language_code,
                   v.language_name,
                   COALESCE(bn.localized_name, %s) AS book_name,
                   bv.text,
                   bv.clean_text
            FROM bible_verses bv
            JOIN bible_versions v ON v.id = bv.version_id
            LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = bv.book_number
            WHERE bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
            {version_filter}
            ORDER BY v.language_name, v.is_default DESC, v.name
            """,
            [book["canonical_name"], *params],
        )
        comparisons = [dict(r) for r in cur.fetchall()]
        if not comparisons:
            raise HTTPException(status_code=404, detail="Verse not found")

        return {
            "reference": f"{book['canonical_name']} {chapter}:{verse}",
            "book_number": book_number,
            "canonical_name": book["canonical_name"],
            "chapter": chapter,
            "verse": verse,
            "comparisons": comparisons,
        }


@router.get("/search")
def search_verses(
    q: str = Query(..., min_length=2),
    version_code: str = Query("kjvpce"),
    testament: str | None = Query(None, description="OT or NT"),
    limit: int = Query(40, ge=1, le=100),
):
    with get_cursor() as cur:
        cur.execute("SELECT id, code, name FROM bible_versions WHERE code = %s", (version_code.lower(),))
        ver = cur.fetchone()
        if not ver:
            raise HTTPException(status_code=404, detail=f"Version '{version_code}' not found")

        filters = ["bv.version_id = %s"]
        params: list = [ver["id"]]

        if testament and testament.upper() in ("OT", "NT"):
            filters.append("b.testament = %s")
            params.append(testament.upper())

        where_base = " AND ".join(filters)

        # Prefer full-text search, fall back to trigram / ILIKE for partial words or non-Latin scripts
        cur.execute(
            f"""
            SELECT bv.book_number,
                   COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                   b.canonical_name,
                   bv.chapter,
                   bv.verse,
                   bv.clean_text
            FROM bible_verses bv
            JOIN bible_books b ON b.book_number = bv.book_number
            LEFT JOIN bible_book_names bn ON bn.version_id = bv.version_id AND bn.book_number = bv.book_number
            WHERE {where_base}
              AND (
                  bv.search_vector @@ plainto_tsquery('simple', %s)
                  OR bv.clean_text ILIKE %s
              )
            ORDER BY (bv.search_vector @@ plainto_tsquery('simple', %s)) DESC,
                     bv.book_number, bv.chapter, bv.verse
            LIMIT %s
            """,
            [*params, q, f"%{q}%", q, limit],
        )
        results = [dict(r) for r in cur.fetchall()]
        return {
            "query": q,
            "version_code": ver["code"],
            "version_name": ver["name"],
            "count": len(results),
            "results": results,
        }


@router.get("/daily-verse")
def get_daily_verse(version_code: str = Query("kjvpce")):
    day_of_year = date.today().timetuple().tm_yday
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT dv.day_of_year, dv.book_number, dv.chapter, dv.verse,
                   dv.theme, dv.devotional, dv.reflection, dv.prayer_point,
                   dv.daily_confession, dv.practical_action,
                   b.canonical_name,
                   COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                   bv.clean_text AS text,
                   v.code AS version_code,
                   v.name AS version_name
            FROM daily_verses dv
            JOIN bible_books b ON b.book_number = dv.book_number
            JOIN bible_versions v ON v.code = %s
            LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = dv.book_number
            LEFT JOIN bible_verses bv ON bv.version_id = v.id
                AND bv.book_number = dv.book_number
                AND bv.chapter = dv.chapter
                AND bv.verse = dv.verse
            WHERE dv.day_of_year = %s
            """,
            (version_code.lower(), day_of_year),
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Daily verse not found")
        result = dict(row)
        result["reference"] = f"{result['book_name']} {result['chapter']}:{result['verse']}"
        return result


@router.get("/prayer-moment")
def get_prayer_moment(
    slot: str = Query("morning", pattern="^(morning|noon|evening)$"),
    month: int = Query(..., ge=1, le=12),
    day: int = Query(..., ge=1, le=31),
    weekday: int = Query(1, ge=1, le=7),  # 1=Mon .. 7=Sun
    version_code: str = Query("kjvpce"),
):
    month_names = [
        "", "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]
    month_name = month_names[month]

    # Select scripture (book_number, chapter, verse) + contextual theme & prayer
    # Special day-of-month / calendar rules first, then slot-specific rotation
    if day == 1:
        if slot == "morning":
            book_num, ch, v = 25, 3, 22  # Lamentations 3:22
            title = f"New Month & New Morning ({month_name} 1)"
            theme = "New Mercies for a New Month"
            prayer = (
                f"Heavenly Father, thank You for bringing me into the morning of {month_name} 1st. "
                f"Your mercies are new every morning and Your faithfulness is great. "
                f"I commit this new month and every step of today into Your hands. "
                f"Lead me in wisdom, protect my going out and coming in, and let Your favor rest upon all I do in Jesus' name. Amen."
            )
        elif slot == "noon":
            book_num, ch, v = 23, 43, 19  # Isaiah 43:19
            title = f"Midday Renewal • {month_name} 1"
            theme = "God Doing a New Thing"
            prayer = (
                f"Lord, at the midday hour of this first day of {month_name}, I thank You for making a way in the wilderness "
                f"and streams in the desert. Renew my strength for the rest of today, sharpen my focus, "
                f"and help me walk in expectation of the new things You are doing this month. Amen."
            )
        else:
            book_num, ch, v = 19, 90, 14  # Psalm 90:14
            title = f"Evening Thanksgiving • {month_name} 1"
            theme = "Closing Day One in Gratitude"
            prayer = (
                f"Father, as the first day of {month_name} draws to a close, thank You for Your steady hand over my life today. "
                f"Satisfy my heart with Your unfailing love tonight, grant me peaceful rest, "
                f"and prepare my spirit for all that lies ahead this month. Amen."
            )
    elif month == 12 and day in (24, 25):
        book_num, ch, v = 42, 2, 11  # Luke 2:11
        title = f"Christmas Season • {month_name} {day}"
        theme = "The Gift of Christ Our Savior"
        prayer = (
            f"Lord Jesus, in this {slot} hour on {month_name} {day}, I worship You as Savior, Prince of Peace, and Emmanuel. "
            f"Fill my home and heart with Your joy and love, and let Your light shine through me to everyone around me. Amen."
        )
    elif weekday == 7:  # Sunday
        if slot == "morning":
            book_num, ch, v = 19, 118, 24
            title = f"Sunday Morning • {month_name} {day}"
            theme = "Rejoicing in the Lord's Day"
            prayer = (
                f"Lord, this is the day You have made; I will rejoice and be glad in it. "
                f"Prepare my heart to worship You in spirit and in truth this Sunday morning on {month_name} {day}. Amen."
            )
        elif slot == "noon":
            book_num, ch, v = 19, 122, 1
            title = f"Sunday Midday • {month_name} {day}"
            theme = "Joy in God's Presence"
            prayer = (
                f"Father, thank You for the fellowship of believers and Your living Word today. "
                f"Let the truth I have heard take deep root in my heart and bear fruit this week. Amen."
            )
        else:
            book_num, ch, v = 19, 4, 8
            title = f"Sunday Evening • {month_name} {day}"
            theme = "Resting in God's Peace"
            prayer = (
                f"Lord, as Sunday night settles in, I lie down in peace and trust You for the new week ahead. "
                f"Guard my mind and body through the night. Amen."
            )
    else:
        slot_verses = {
            "morning": [
                (19, 5, 3, "Morning Dedication", "Lord, in the morning You hear my voice. I lay this day before You—guide my decisions, guard my words, and help me walk in Your light today. Amen."),
                (19, 143, 8, "Guidance for Today", "Father, let the morning bring me word of Your unfailing love, for I have put my trust in You. Show me the way I should go today. Amen."),
                (20, 3, 5, "Trusting God Early", "Lord, as I begin this morning, I trust You with all my heart and lean not on my own understanding. Direct my paths today. Amen."),
                (19, 90, 14, "Satisfied in Mercy", "Father, satisfy me this morning with Your unfailing love, so that I may sing for joy and be glad all my days. Amen."),
            ],
            "noon": [
                (23, 40, 31, "Midday Strength", "Lord, at this midday hour I wait upon You for renewed strength. Lift me up above fatigue and worry so I can finish today strong. Amen."),
                (50, 4, 6, "Midday Peace", "Father, I bring every care of this afternoon to You in prayer and thanksgiving. Let Your peace guard my heart and mind in Christ. Amen."),
                (19, 121, 1, "Help at Noon", "I lift my eyes to You, Lord, the Maker of heaven and earth. Thank You for being my helper and keeper through the middle of this day. Amen."),
                (59, 1, 5, "Wisdom for Decisions", "Lord, give me clarity and heavenly wisdom for every conversation and task before me this afternoon. Amen."),
            ],
            "evening": [
                (19, 4, 8, "Peaceful Rest", "Father, thank You for carrying me through today. I lie down and sleep in peace, for You alone make me dwell in safety. Amen."),
                (19, 91, 1, "Evening Shelter", "Lord, as night falls, I dwell in Your shelter and rest in the shadow of the Almighty. Protect my household tonight. Amen."),
                (40, 11, 28, "Rest for the Soul", "Jesus, I bring the burdens of today to You and receive Your promised rest for my soul. Refresh me as I sleep. Amen."),
                (19, 103, 1, "Evening Gratitude", "Bless the Lord, O my soul, and forget not all His benefits today. Thank You for Your mercy, provision, and grace. Amen."),
            ],
        }
        choices = slot_verses[slot]
        book_num, ch, v, theme, prayer = choices[(day + month) % len(choices)]
        slot_label = {"morning": "Morning Prayer", "noon": "Midday Prayer", "evening": "Evening Prayer"}[slot]
        title = f"{slot_label} • {month_name} {day}"

    with get_cursor() as cur:
        cur.execute(
            """
            SELECT b.canonical_name,
                   COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                   bv.clean_text AS text,
                   v.code AS version_code,
                   v.name AS version_name
            FROM bible_books b
            JOIN bible_versions v ON v.code = %s
            LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = b.book_number
            LEFT JOIN bible_verses bv ON bv.version_id = v.id
                AND bv.book_number = b.book_number AND bv.chapter = %s AND bv.verse = %s
            WHERE b.book_number = %s
            """,
            (version_code.lower(), ch, v, book_num),
        )
        row = cur.fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Scripture not found")

    return {
        "slot": slot,
        "title": title,
        "theme": theme,
        "prayer": prayer,
        "book_number": book_num,
        "chapter": ch,
        "verse": v,
        "reference": f"{row['book_name']} {ch}:{v}",
        "verse_text": row["text"],
        "version_name": row["version_name"],
        "version_code": row["version_code"],
    }


@router.get("/connections/{book_number}/{chapter}/{verse}")
def get_scripture_connections(
    book_number: int,
    chapter: int,
    verse: int,
    version_code: str = Query("kjvpce"),
):
    stopwords = {"that", "this", "with", "from", "have", "they", "them", "will", "shall", "unto", "lord", "which", "were", "their", "your", "when", "into", "what", "there"}
    with get_cursor() as cur:
        cur.execute(
            """
            SELECT bv.clean_text, b.canonical_name
            FROM bible_verses bv
            JOIN bible_books b ON b.book_number = bv.book_number
            JOIN bible_versions v ON v.id = bv.version_id
            WHERE v.code = %s AND bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s
            """,
            (version_code.lower(), book_number, chapter, verse),
        )
        src = cur.fetchone()
        if not src:
            raise HTTPException(status_code=404, detail="Source verse not found")

        words = [
            "".join(ch for ch in w.lower() if ch.isalpha())
            for w in src["clean_text"].split()
        ]
        keywords = [w for w in dict.fromkeys(words) if len(w) >= 4 and w not in stopwords][:4]

        connections = []
        if keywords:
            cur.execute(
                """
                SELECT bv.book_number, b.canonical_name,
                       COALESCE(bn.localized_name, b.canonical_name) AS book_name,
                       bv.chapter, bv.verse, bv.clean_text
                FROM bible_verses bv
                JOIN bible_books b ON b.book_number = bv.book_number
                JOIN bible_versions v ON v.id = bv.version_id
                LEFT JOIN bible_book_names bn ON bn.version_id = v.id AND bn.book_number = bv.book_number
                WHERE v.code = %s
                  AND NOT (bv.book_number = %s AND bv.chapter = %s AND bv.verse = %s)
                  AND bv.search_vector @@ to_tsquery('simple', %s)
                ORDER BY ts_rank(bv.search_vector, to_tsquery('simple', %s)) DESC, bv.book_number
                LIMIT 8
                """,
                (version_code.lower(), book_number, chapter, verse, " | ".join(keywords), " & ".join(keywords[:2]) if len(keywords) >= 2 else keywords[0]),
            )
            for r in cur.fetchall():
                d = dict(r)
                d["reference"] = f"{d['book_name']} {d['chapter']}:{d['verse']}"
                connections.append(d)

        return {
            "source_reference": f"{src['canonical_name']} {chapter}:{verse}",
            "source_text": src["clean_text"],
            "keywords": keywords,
            "connections": connections,
        }


@router.get("/download/{version_code}")
def download_version_offline(version_code: str):
    with get_cursor() as cur:
        cur.execute("SELECT id, code, name, language_code, language_name, testament_scope FROM bible_versions WHERE code = %s", (version_code.lower(),))
        ver = cur.fetchone()
        if not ver:
            raise HTTPException(status_code=404, detail="Version not found")

        cur.execute(
            """
            SELECT b.book_number,
                   b.canonical_name,
                   COALESCE(bn.localized_name, b.canonical_name) AS localized_name,
                   b.abbreviation,
                   b.testament,
                   b.book_group,
                   COALESCE(NULLIF(bn.chapter_count, 0), b.chapter_count) AS chapter_count,
                   (bn.book_number IS NOT NULL) AS available_in_version
            FROM bible_books b
            LEFT JOIN bible_book_names bn ON bn.book_number = b.book_number AND bn.version_id = %s
            ORDER BY b.book_number
            """,
            (ver["id"],),
        )
        books = [dict(r) for r in cur.fetchall()]

        cur.execute(
            """
            SELECT book_number, chapter, verse, clean_text
            FROM bible_verses
            WHERE version_id = %s
            ORDER BY book_number, chapter, verse
            """,
            (ver["id"],),
        )
        chapters: dict[str, list[dict]] = {}
        for r in cur.fetchall():
            key = f"{r['book_number']}:{r['chapter']}"
            chapters.setdefault(key, []).append({"verse": r["verse"], "clean_text": r["clean_text"]})

        return {
            "version": dict(ver),
            "books": books,
            "chapters": chapters,
        }
