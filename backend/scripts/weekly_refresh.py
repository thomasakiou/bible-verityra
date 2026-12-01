from datetime import date
import json
import os
import random
import re
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

WEEKLY_TOPICS = [
    ("Faith & Courage", "Hebrews 11:1", "faith"),
    ("Forgiveness & Grace", "Ephesians 4:32", "forgive"),
    ("Wisdom for Daily Life", "James 1:5", "wisdom"),
    ("Peace Over Anxiety", "Philippians 4:6-7", "peace"),
    ("Love & Service", "1 Corinthians 13:4", "love"),
    ("Prayer & Fasting", "Matthew 6:6", "pray"),
]


def run_weekly_refresh(cur) -> dict:
    iso = date.today().isocalendar()
    week_key = f"{iso.year}-W{iso.week:02d}"
    rng = random.Random(iso.year * 100 + iso.week)

    # 1. Generate 25 fresh weekly quiz questions from bible_db seeded by ISO week
    cur.execute("SELECT id FROM bible_versions WHERE code = 'kjvpce'")
    v_row = cur.fetchone()
    if not v_row:
        return {"week": week_key, "new_questions": 0, "new_family_lessons": 0}
    version_id = v_row[0]

    cur.execute("SELECT book_number, canonical_name, testament FROM bible_books")
    books = cur.fetchall()
    book_map = {bn: (name, test) for bn, name, test in books}
    ot_books = [name for _, name, test in books if test == "OT"]
    nt_books = [name for _, name, test in books if test == "NT"]

    cur.execute(
        """
        SELECT bv.book_number, bv.chapter, bv.verse, bv.clean_text
        FROM bible_verses bv
        WHERE bv.version_id = %s AND LENGTH(bv.clean_text) BETWEEN 60 AND 190
        ORDER BY bv.book_number, bv.chapter, bv.verse
        """,
        (version_id,),
    )
    verses = cur.fetchall()
    rng.shuffle(verses)

    cur.execute("SELECT question FROM quiz_questions")
    existing = {r[0] for r in cur.fetchall()}

    new_qs = []
    for bn, ch, v, txt in verses:
        if len(new_qs) >= 25:
            break
        bname, test = book_map[bn]
        if bname.lower() in txt.lower():
            continue
        pool = ot_books if test == "OT" else nt_books
        others = rng.sample([b for b in pool if b != bname], 3)
        opts = others + [bname]
        rng.shuffle(opts)
        q_text = f"[{week_key}] Guess the book: \"{txt}\""
        if q_text in existing:
            continue
        existing.add(q_text)
        diff = rng.choice(["easy", "medium", "hard"])
        new_qs.append(("GuessBook", diff, q_text, json.dumps(opts), opts.index(bname), f"{bname} {ch}:{v}", f"Weekly challenge passage from {bname} {ch}:{v}."))

    if new_qs:
        execute_values(
            cur,
            "INSERT INTO quiz_questions (category, difficulty, question, options, correct_index, reference, explanation) VALUES %s",
            new_qs,
        )

    # 2. Generate a fresh weekly Family Bible Mode lesson
    topic, ref, kw = WEEKLY_TOPICS[iso.week % len(WEEKLY_TOPICS)]
    lesson_title = f"Weekly Family Lesson ({week_key}): {topic}"
    cur.execute("SELECT 1 FROM family_lessons WHERE title = %s", (lesson_title,))
    new_lessons = 0
    if not cur.fetchone():
        cur.execute(
            """
            SELECT b.canonical_name, bv.chapter, bv.verse, bv.clean_text
            FROM bible_verses bv
            JOIN bible_books b ON b.book_number = bv.book_number
            WHERE bv.version_id = %s AND bv.clean_text ILIKE %s
            ORDER BY bv.book_number LIMIT 1
            """,
            (version_id, f"%{kw}%"),
        )
        sample = cur.fetchone()
        verse_quote = sample[3] if sample else "Trust in the LORD with all thine heart."
        sample_ref = f"{sample[0]} {sample[1]}:{sample[2]}" if sample else ref
        cur.execute(
            """
            INSERT INTO family_lessons (title, age_group, scripture_reference, story_summary, family_activity, quiz_question, quiz_answer)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            """,
            (
                lesson_title,
                "All Ages",
                sample_ref,
                f"This week our family explores '{topic}'. Read {sample_ref} together: \"{verse_quote}\" Discuss how God shows His faithfulness through this truth.",
                f"1) Read {sample_ref} aloud together. 2) Each person shares one way to practice {topic.lower()} this week. 3) Close in a short family prayer.",
                f"Which Bible passage is our family memory verse for {week_key}?",
                sample_ref,
            ),
        )
        new_lessons = 1

    return {"week": week_key, "new_questions": len(new_qs), "new_family_lessons": new_lessons}


def main():
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            res = run_weekly_refresh(cur)
            print("Weekly refresh complete:", res)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
