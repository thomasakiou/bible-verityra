import os
import re
import time
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

REPO_DIR = r"C:\Users\Thomas\.gemini\antigravity\brain\0e146da7-992c-44c1-bea2-827049a5cf13\scratch\AionianBible_DataFileSource"

USFM_TO_NUM = {
    "GEN": 1, "EXO": 2, "LEV": 3, "NUM": 4, "DEU": 5, "JOS": 6, "JDG": 7, "RUT": 8,
    "1SA": 9, "2SA": 10, "1KI": 11, "2KI": 12, "1CH": 13, "2CH": 14, "EZR": 15, "NEH": 16,
    "EST": 17, "JOB": 18, "PSA": 19, "PRO": 20, "ECC": 21, "SNG": 22, "SOL": 22, "ISA": 23, "JER": 24,
    "LAM": 25, "EZK": 26, "EZE": 26, "DAN": 27, "HOS": 28, "JOL": 29, "JOE": 29, "AMO": 30, "OBA": 31, "JON": 32,
    "MIC": 33, "NAM": 34, "NAH": 34, "HAB": 35, "ZEP": 36, "HAG": 37, "ZEC": 38, "MAL": 39,
    "MAT": 40, "MRK": 41, "MAR": 41, "LUK": 42, "JHN": 43, "JOH": 43, "ACT": 44, "ROM": 45, "1CO": 46, "2CO": 47,
    "GAL": 48, "EPH": 49, "PHP": 50, "PHI": 50, "COL": 51, "1TH": 52, "2TH": 53, "1TI": 54, "2TI": 55,
    "TIT": 56, "PHM": 57, "HEB": 58, "JAS": 59, "JAM": 59, "1PE": 60, "2PE": 61, "1JN": 62, "1JO": 62, "2JN": 63, "2JO": 63,
    "3JN": 64, "3JO": 64, "JUD": 65, "REV": 66,
}

# (filename, code, display_name, lang_code, lang_name)
TARGETS = [
    ("Holy-Bible---Igbo---Igbo-Bible---Source-Edition.VPL.txt", "igbo", "Igbo Bible (Baịbụlụ Nsọ)", "ig", "Igbo"),
    ("Holy-Bible---Hausa---Hausa-Bible---Source-Edition.VPL.txt", "hausa_std", "Hausa Bible (Littafi Mai Tsarki)", "ha", "Hausa"),
    ("Holy-Bible---Hausa---Contemporary---Source-Edition.VPL.txt", "hausa_new", "Hausa Contemporary Bible", "ha", "Hausa"),
    ("Holy-Bible---English---Berean-Standard---Source-Edition.VPL.txt", "bsb", "Berean Standard Bible (BSB)", "en", "English"),
    ("Holy-Bible---English---Bible-in-Basic-English---Source-Edition.VPL.txt", "bbe", "Bible in Basic English (BBE)", "en", "English"),
    ("Holy-Bible---English---Darby-Translation---Source-Edition.VPL.txt", "darby", "Darby Translation", "en", "English"),
    ("Holy-Bible---English---Douay-Rheims-1899---Source-Edition.VPL.txt", "drb", "Douay-Rheims 1899", "en", "English"),
    ("Holy-Bible---English---Free-Bible-Version---Source-Edition.VPL.txt", "fbv", "Free Bible Version", "en", "English"),
    ("Holy-Bible---English---Geneva-Bible---Source-Edition.VPL.txt", "geneva", "Geneva Bible (1599)", "en", "English"),
    ("Holy-Bible---English---Literal-Standard---Source-Edition.VPL.txt", "lsv", "Literal Standard Version (LSV)", "en", "English"),
    ("Holy-Bible---English---Majority-Standard-Bible---Source-Edition.VPL.txt", "msb", "Majority Standard Bible (MSB)", "en", "English"),
    ("Holy-Bible---English---Open-English-Bible-US---Source-Edition.VPL.txt", "oeb", "Open English Bible (US)", "en", "English"),
    ("Holy-Bible---English---Plain-English-Version---Source-Edition.VPL.txt", "pev", "Plain English Version", "en", "English"),
    ("Holy-Bible---English---Revised-Version---Source-Edition.VPL.txt", "rv", "English Revised Version (1885)", "en", "English"),
    ("Holy-Bible---English---World-English-Bible-Updated---Source-Edition.VPL.txt", "webu", "World English Bible Updated", "en", "English"),
    ("Holy-Bible---English---Youngs-Literal-Translation---Source-Edition.VPL.txt", "ylt", "Young's Literal Translation (YLT)", "en", "English"),
]

VPL_RE = re.compile(r"^([1-3]?[A-Z]{2,3})\s+(\d+):(\d+)\s+(.+)$")


def parse_vpl(filepath: str):
    verses = []
    book_chapters = {}
    seen = set()
    with open(filepath, "r", encoding="utf-8-sig") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("##"):
                continue
            m = VPL_RE.match(line)
            if not m:
                continue
            usfm, ch_s, v_s, txt = m.group(1), m.group(2), m.group(3), m.group(4).strip()
            bnum = USFM_TO_NUM.get(usfm)
            if not bnum or not txt:
                continue
            ch, vnum = int(ch_s), int(v_s)
            key = (bnum, ch, vnum)
            if key in seen:
                continue
            seen.add(key)
            verses.append((bnum, ch, vnum, txt, txt))
            if ch > book_chapters.get(bnum, 0):
                book_chapters[bnum] = ch
    return verses, book_chapters


def main():
    t0 = time.time()
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = False
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT book_number, canonical_name FROM bible_books")
            canon_names = dict(cur.fetchall())

            total_imported = 0
            for fname, code, name, lang_code, lang_name in TARGETS:
                fpath = os.path.join(REPO_DIR, fname)
                if not os.path.exists(fpath):
                    print(f"[MISSING] {fname}")
                    continue

                verses, book_chapters = parse_vpl(fpath)
                if not verses:
                    print(f"[EMPTY] {fname}")
                    continue

                min_book = min(book_chapters.keys())
                scope = "NT" if min_book >= 40 else "FULL"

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
                    (code, name, lang_code, lang_name, "AionianBible DataFileSource (Nainoia Inc)", False, scope, False),
                )
                version_id = cur.fetchone()[0]

                bn_rows = [
                    (version_id, bnum, canon_names.get(bnum, f"Book {bnum}"), max_ch)
                    for bnum, max_ch in sorted(book_chapters.items())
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

                cur.execute("SELECT COUNT(*) FROM bible_verses WHERE version_id = %s", (version_id,))
                if cur.fetchone()[0] == len(verses):
                    print(f"  [OK] {code} ({lang_name}): already has {len(verses)} verses")
                    conn.commit()
                    continue

                cur.execute("DELETE FROM bible_verses WHERE version_id = %s", (version_id,))
                v_rows = [(version_id, bnum, ch, vnum, txt, ctxt) for (bnum, ch, vnum, txt, ctxt) in verses]
                execute_values(
                    cur,
                    "INSERT INTO bible_verses (version_id, book_number, chapter, verse, text, clean_text) VALUES %s",
                    v_rows,
                    page_size=5000,
                )
                conn.commit()
                total_imported += len(v_rows)
                print(f"  [IMPORTED] {code} ({lang_name} - {name}): {len(v_rows)} verses")

            print(f"Done in {time.time() - t0:.2f}s! Newly imported verses: {total_imported}")
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    main()
