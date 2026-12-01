import csv
import os
import re
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

SRC_DIR = r"C:\Users\Thomas\.gemini\antigravity\brain\0e146da7-992c-44c1-bea2-827049a5cf13\scratch\pygconverter\Yobuba Bible CSV"
LEADING_NUM_RE = re.compile(r"^\s*\d+\s+")
WS_RE = re.compile(r"\s+")


def main():
    books_path = os.path.join(SRC_DIR, "books.csv")
    verses_path = os.path.join(SRC_DIR, "verses.csv")

    book_num_by_name = {}
    book_names = {}
    with open(books_path, "r", encoding="utf-8-sig", newline="") as f:
        for row in csv.reader(f):
            if len(row) < 3:
                continue
            bnum = int(row[0].strip())
            bname = row[2].strip()
            book_num_by_name[bname.lower()] = bnum
            book_names[bnum] = bname

    verses = []
    book_chapters = {}
    seen = set()

    with open(verses_path, "r", encoding="utf-8-sig", newline="") as f:
        for row in csv.reader(f):
            if len(row) < 4:
                continue
            bname = row[0].strip()
            bnum = book_num_by_name.get(bname.lower())
            if bnum is None:
                continue
            try:
                ch = int(row[1].strip())
                vnum = int(row[2].strip())
            except ValueError:
                continue

            raw_txt = WS_RE.sub(" ", row[3]).strip()
            clean_txt = LEADING_NUM_RE.sub("", raw_txt).strip()
            if not clean_txt:
                continue

            key = (bnum, ch, vnum)
            if key in seen:
                continue
            seen.add(key)

            verses.append((bnum, ch, vnum, clean_txt, clean_txt))
            if ch > book_chapters.get(bnum, 0):
                book_chapters[bnum] = ch

    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = False
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO bible_versions (code, name, language_code, language_name, copyright, has_strongs, testament_scope, is_default)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                ON CONFLICT (code) DO UPDATE SET
                    name = EXCLUDED.name,
                    language_code = EXCLUDED.language_code,
                    language_name = EXCLUDED.language_name,
                    copyright = EXCLUDED.copyright,
                    testament_scope = EXCLUDED.testament_scope
                RETURNING id
                """,
                ("yoruba", "Bibeli Mimọ (Yoruba)", "yo", "Yoruba", "Public Domain (via pygconverter)", False, "FULL", False),
            )
            version_id = cur.fetchone()[0]

            bn_rows = [
                (version_id, bnum, bname, book_chapters.get(bnum, 0))
                for bnum, bname in sorted(book_names.items())
            ]
            execute_values(
                cur,
                """
                INSERT INTO bible_book_names (version_id, book_number, localized_name, chapter_count)
                VALUES %s
                ON CONFLICT (version_id, book_number) DO UPDATE SET
                    localized_name = EXCLUDED.localized_name,
                    chapter_count = EXCLUDED.chapter_count
                """,
                bn_rows,
            )

            cur.execute("DELETE FROM bible_verses WHERE version_id = %s", (version_id,))
            v_rows = [(version_id, bnum, ch, vnum, txt, ctxt) for (bnum, ch, vnum, txt, ctxt) in verses]
            execute_values(
                cur,
                "INSERT INTO bible_verses (version_id, book_number, chapter, verse, text, clean_text) VALUES %s",
                v_rows,
                page_size=5000,
            )
            conn.commit()
            print(f"Imported Yoruba Bible ('yoruba'): {len(book_names)} books, {len(v_rows)} verses!")
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    main()
