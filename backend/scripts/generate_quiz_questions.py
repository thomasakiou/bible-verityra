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

STOPWORDS = {
    "which", "their", "there", "these", "those", "shall", "should", "would",
    "could", "about", "after", "before", "among", "because", "through",
    "against", "where", "every", "other", "being", "having", "without",
    "within", "under", "until", "while", "whose", "wherefore", "therefore",
    "unto", "thee", "thou", "thine", "thy", "ye", "hath", "doth", "shalt",
    "wilt", "art", "wert", "saith", "spake", "behold", "verily", "things",
    "thing", "people", "children", "house", "place", "hand", "hands",
}

SPEAKERS = [
    "Jesus", "Paul", "David", "Moses", "Peter", "Solomon",
    "Abraham", "Samuel", "Isaiah", "John", "Joshua", "Elijah",
]


def main():
    rng = random.Random(2026)
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = True

    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS user_seen_questions (
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    question_id INTEGER NOT NULL REFERENCES quiz_questions(id) ON DELETE CASCADE,
                    seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
                    PRIMARY KEY (user_id, question_id)
                );
                """
            )

            cur.execute("SELECT id FROM bible_versions WHERE code = 'kjvpce'")
            ver_row = cur.fetchone()
            if not ver_row:
                raise RuntimeError("kjvpce version not found in bible_versions")
            version_id = ver_row[0]

            cur.execute("SELECT book_number, canonical_name, testament FROM bible_books ORDER BY book_number")
            books = cur.fetchall()
            book_map = {bn: (name, test) for bn, name, test in books}
            ot_books = [name for _, name, test in books if test == "OT"]
            nt_books = [name for _, name, test in books if test == "NT"]

            cur.execute(
                """
                SELECT bv.book_number, bv.chapter, bv.verse, bv.clean_text
                FROM bible_verses bv
                WHERE bv.version_id = %s
                  AND LENGTH(bv.clean_text) BETWEEN 55 AND 210
                ORDER BY bv.book_number, bv.chapter, bv.verse
                """,
                (version_id,),
            )
            all_verses = cur.fetchall()

            cur.execute("SELECT question FROM quiz_questions")
            existing_questions = {r[0] for r in cur.fetchall()}

            generated = []  # (category, difficulty, question, options_json, correct_index, reference, explanation)

            def add_q(cat, diff, q_text, opts, correct_idx, ref, exp):
                if q_text in existing_questions:
                    return False
                existing_questions.add(q_text)
                generated.append((cat, diff, q_text, json.dumps(opts), correct_idx, ref, exp))
                return True

            # Build a pool of clean candidate words for missing-word distractors
            word_pool = set()
            for _, _, _, txt in all_verses[:4000]:
                for w in re.findall(r"\b[a-z]{5,11}\b", txt.lower()):
                    if w not in STOPWORDS:
                        word_pool.add(w)
            word_pool_list = sorted(word_pool)

            # 1. WhoSaidIt (~200 questions from direct speech in bible_verses)
            who_count = 0
            shuffled_verses = list(all_verses)
            rng.shuffle(shuffled_verses)
            for bn, ch, v, txt in shuffled_verses:
                if who_count >= 220:
                    break
                for spk in SPEAKERS:
                    m = re.search(rf"\b{spk}\s+(?:answered and )?said(?:\s+unto\s+\w+)?,\s+([^;]+[\.\?\!])", txt)
                    if m:
                        quote = m.group(1).strip().strip('"')
                        if 25 <= len(quote) <= 140:
                            others = rng.sample([s for s in SPEAKERS if s != spk], 3)
                            opts = others + [spk]
                            rng.shuffle(opts)
                            c_idx = opts.index(spk)
                            bname, _ = book_map[bn]
                            ref = f"{bname} {ch}:{v}"
                            q_text = f"Who said: '{quote}'"
                            exp = f"In {ref}, {spk} spoke these words: \"{txt}\""
                            if add_q("WhoSaidIt", "medium", q_text, opts, c_idx, ref, exp):
                                who_count += 1
                                break

            # 2. GuessBook (~380 questions)
            guess_count = 0
            for bn, ch, v, txt in shuffled_verses:
                if guess_count >= 380:
                    break
                bname, test = book_map[bn]
                # Avoid giving away the book name inside the verse
                if bname.lower() in txt.lower():
                    continue
                pool = ot_books if test == "OT" else nt_books
                others = rng.sample([b for b in pool if b != bname], 3)
                opts = others + [bname]
                rng.shuffle(opts)
                c_idx = opts.index(bname)
                ref = f"{bname} {ch}:{v}"
                q_text = f"Guess the Bible book from this passage: \"{txt}\""
                exp = f"This verse is found in {ref}."
                if add_q("GuessBook", "medium", q_text, opts, c_idx, ref, exp):
                    guess_count += 1

            # 3. Verses — Complete the missing word (~380 questions)
            verse_count = 0
            for bn, ch, v, txt in shuffled_verses:
                if verse_count >= 380:
                    break
                candidates = [w for w in re.findall(r"\b[a-z]{5,11}\b", txt.lower()) if w not in STOPWORDS]
                if not candidates:
                    continue
                target = rng.choice(candidates)
                masked = re.sub(rf"\b{re.escape(target)}\b", "_____", txt, count=1, flags=re.IGNORECASE)
                if masked == txt:
                    continue
                distractors = rng.sample([w for w in word_pool_list if w != target], 3)
                opts = distractors + [target]
                rng.shuffle(opts)
                c_idx = opts.index(target)
                bname, _ = book_map[bn]
                ref = f"{bname} {ch}:{v}"
                q_text = f"Complete the missing word in {ref}: \"{masked}\""
                exp = f"The missing word in {ref} is '{target}'."
                if add_q("Verses", "easy", q_text, opts, c_idx, ref, exp):
                    verse_count += 1

            # 4. OT and NT Testament / Reference questions (~220 questions)
            ot_nt_count = 0
            for bn, ch, v, txt in shuffled_verses:
                if ot_nt_count >= 220:
                    break
                bname, test = book_map[bn]
                if bname.lower() in txt.lower():
                    continue
                pool = ot_books if test == "OT" else nt_books
                others = rng.sample([b for b in pool if b != bname], 3)
                opts = others + [bname]
                rng.shuffle(opts)
                c_idx = opts.index(bname)
                ref = f"{bname} {ch}:{v}"
                q_text = f"Which {test} book contains the verse: \"{txt}\""
                exp = f"This passage is in {ref} ({test})."
                if add_q(test, "hard", q_text, opts, c_idx, ref, exp):
                    ot_nt_count += 1

            if generated:
                execute_values(
                    cur,
                    """
                    INSERT INTO quiz_questions (category, difficulty, question, options, correct_index, reference, explanation)
                    VALUES %s
                    """,
                    generated,
                    page_size=500,
                )

            cur.execute("SELECT COUNT(*) FROM quiz_questions")
            total = cur.fetchone()[0]
            print(
                f"Inserted {len(generated)} new questions "
                f"(WhoSaidIt={who_count}, GuessBook={guess_count}, Verses={verse_count}, OT/NT={ot_nt_count}). "
                f"Total quiz_questions in bible_db: {total}"
            )
    finally:
        conn.close()


if __name__ == "__main__":
    main()
