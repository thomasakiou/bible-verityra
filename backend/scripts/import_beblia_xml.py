import os
import re
import time
import xml.etree.ElementTree as ET
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

DEFAULT_DIR = r"C:\Users\Thomas\Desktop\Holy-Bible-XML-Format-master\Holy-Bible-XML-Format-master"
FALLBACK_DIR = r"C:\Users\Thomas\.gemini\antigravity\brain\0e146da7-992c-44c1-bea2-827049a5cf13\scratch\Holy-Bible-XML-Format"
XML_DIR = os.getenv("BEBLIA_DIR", DEFAULT_DIR if os.path.isdir(DEFAULT_DIR) else FALLBACK_DIR)

# (filename, code, display_name, lang_code, lang_name)
TARGETS = [
    ("NigerianPidginBible.xml", "pcm", "Nigerian Pidgin Bible", "pcm", "Nigerian Pidgin"),
    ("EnglishAmplifiedBible.xml", "amp", "Amplified Bible (AMP)", "en", "English"),
    ("EnglishAmplifiedClassicBible.xml", "ampc", "Amplified Bible Classic (AMPC)", "en", "English"),
    ("EnglishCSBBible.xml", "csb", "Christian Standard Bible (CSB)", "en", "English"),
    ("EnglishEASYBible.xml", "easy", "EasyEnglish Bible", "en", "English"),
    ("EnglishERVBible.xml", "erv", "Easy-to-Read Version (ERV)", "en", "English"),
    ("EnglishESVBible.xml", "esv", "English Standard Version (ESV)", "en", "English"),
    ("EnglishGNTBible.xml", "gnt", "Good News Translation (GNT)", "en", "English"),
    ("EnglishGWBible.xml", "gw", "GOD'S WORD Translation (GW)", "en", "English"),
    ("EnglishHCSBBible.xml", "hcsb", "Holman Christian Standard Bible (HCSB)", "en", "English"),
    ("EnglishLSBBible.xml", "lsb", "Legacy Standard Bible (LSB)", "en", "English"),
    ("EnglishMEVBible.xml", "mev", "Modern English Version (MEV)", "en", "English"),
    ("EnglishNASBBible.xml", "nasb", "New American Standard Bible (NASB)", "en", "English"),
    ("EnglishNIRVBible.xml", "nirv", "New International Reader's Version (NIrV)", "en", "English"),
    ("EnglishNIVBible.xml", "niv", "New International Version (NIV)", "en", "English"),
    ("EnglishNKJBible.xml", "nkjv", "New King James Version (NKJV)", "en", "English"),
    ("EnglishNLTBible.xml", "nlt", "New Living Translation (NLT)", "en", "English"),
    ("EnglishNRSVBible.xml", "nrsv", "New Revised Standard Version (NRSV)", "en", "English"),
    ("EnglishPassionBible.xml", "tpt", "The Passion Translation (TPT)", "en", "English"),
    ("EnglishRSVBible.xml", "rsv", "Revised Standard Version (RSV)", "en", "English"),
    ("EnglishTLBible.xml", "tlb", "The Living Bible (TLB)", "en", "English"),
]

WS_RE = re.compile(r"\s+")


def parse_beblia_xml(filepath: str):
    tree = ET.parse(filepath)
    root = tree.getroot()
    copyright_txt = (root.attrib.get("status") or "").strip()

    verses = []
    book_chapters = {}
    seen = set()

    for book_el in root.findall(".//book"):
        try:
            bnum = int(book_el.attrib.get("number", "0"))
        except ValueError:
            continue
        if bnum < 1 or bnum > 66:
            continue

        for ch_el in book_el.findall("./chapter"):
            try:
                ch = int(ch_el.attrib.get("number", "0"))
            except ValueError:
                continue
            if ch < 1:
                continue

            for v_el in ch_el.findall("./verse"):
                try:
                    vnum = int(v_el.attrib.get("number", "0"))
                except ValueError:
                    continue
                if vnum < 1:
                    continue
                txt = WS_RE.sub(" ", "".join(v_el.itertext())).strip()
                if not txt:
                    continue
                key = (bnum, ch, vnum)
                if key in seen:
                    continue
                seen.add(key)
                verses.append((bnum, ch, vnum, txt, txt))
                if ch > book_chapters.get(bnum, 0):
                    book_chapters[bnum] = ch

    return copyright_txt, verses, book_chapters


def main():
    t0 = time.time()
    print(f"Reading XML files from: {XML_DIR}")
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
                fpath = os.path.join(XML_DIR, fname)
                if not os.path.exists(fpath):
                    print(f"  [MISSING] {fname}")
                    continue

                copyright_txt, verses, book_chapters = parse_beblia_xml(fpath)
                if not verses:
                    print(f"  [EMPTY] {fname}")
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
                    (code, name, lang_code, lang_name, copyright_txt, False, scope, False),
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
                    print(f"  [OK] {code} ({name}): already has {len(verses)} verses")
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
