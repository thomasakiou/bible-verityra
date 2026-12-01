import csv
import json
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

TRUTH_DIR = os.getenv("TRUTH_DIR", r"G:\Projects\verityra_bible\truth")

# (book_number, canonical_name, abbreviation, testament, book_group, chapter_count)
CANONICAL_BOOKS = [
    (1, "Genesis", "Gen", "OT", "Pentateuch", 50),
    (2, "Exodus", "Exod", "OT", "Pentateuch", 40),
    (3, "Leviticus", "Lev", "OT", "Pentateuch", 27),
    (4, "Numbers", "Num", "OT", "Pentateuch", 36),
    (5, "Deuteronomy", "Deut", "OT", "Pentateuch", 34),
    (6, "Joshua", "Josh", "OT", "History", 24),
    (7, "Judges", "Judg", "OT", "History", 21),
    (8, "Ruth", "Ruth", "OT", "History", 4),
    (9, "1 Samuel", "1Sam", "OT", "History", 31),
    (10, "2 Samuel", "2Sam", "OT", "History", 24),
    (11, "1 Kings", "1Kgs", "OT", "History", 22),
    (12, "2 Kings", "2Kgs", "OT", "History", 25),
    (13, "1 Chronicles", "1Chr", "OT", "History", 29),
    (14, "2 Chronicles", "2Chr", "OT", "History", 36),
    (15, "Ezra", "Ezra", "OT", "History", 10),
    (16, "Nehemiah", "Neh", "OT", "History", 13),
    (17, "Esther", "Esth", "OT", "History", 10),
    (18, "Job", "Job", "OT", "Poetry", 42),
    (19, "Psalms", "Ps", "OT", "Poetry", 150),
    (20, "Proverbs", "Prov", "OT", "Poetry", 31),
    (21, "Ecclesiastes", "Eccl", "OT", "Poetry", 12),
    (22, "Song of Solomon", "Song", "OT", "Poetry", 8),
    (23, "Isaiah", "Isa", "OT", "Major Prophets", 66),
    (24, "Jeremiah", "Jer", "OT", "Major Prophets", 52),
    (25, "Lamentations", "Lam", "OT", "Major Prophets", 5),
    (26, "Ezekiel", "Ezek", "OT", "Major Prophets", 48),
    (27, "Daniel", "Dan", "OT", "Major Prophets", 12),
    (28, "Hosea", "Hos", "OT", "Minor Prophets", 14),
    (29, "Joel", "Joel", "OT", "Minor Prophets", 3),
    (30, "Amos", "Amos", "OT", "Minor Prophets", 9),
    (31, "Obadiah", "Obad", "OT", "Minor Prophets", 1),
    (32, "Jonah", "Jonah", "OT", "Minor Prophets", 4),
    (33, "Micah", "Mic", "OT", "Minor Prophets", 7),
    (34, "Nahum", "Nah", "OT", "Minor Prophets", 3),
    (35, "Habakkuk", "Hab", "OT", "Minor Prophets", 3),
    (36, "Zephaniah", "Zeph", "OT", "Minor Prophets", 3),
    (37, "Haggai", "Hag", "OT", "Minor Prophets", 2),
    (38, "Zechariah", "Zech", "OT", "Minor Prophets", 14),
    (39, "Malachi", "Mal", "OT", "Minor Prophets", 4),
    (40, "Matthew", "Matt", "NT", "Gospels", 28),
    (41, "Mark", "Mark", "NT", "Gospels", 16),
    (42, "Luke", "Luke", "NT", "Gospels", 24),
    (43, "John", "John", "NT", "Gospels", 21),
    (44, "Acts", "Acts", "NT", "History", 28),
    (45, "Romans", "Rom", "NT", "Pauline Epistles", 16),
    (46, "1 Corinthians", "1Cor", "NT", "Pauline Epistles", 16),
    (47, "2 Corinthians", "2Cor", "NT", "Pauline Epistles", 13),
    (48, "Galatians", "Gal", "NT", "Pauline Epistles", 6),
    (49, "Ephesians", "Eph", "NT", "Pauline Epistles", 6),
    (50, "Philippians", "Phil", "NT", "Pauline Epistles", 4),
    (51, "Colossians", "Col", "NT", "Pauline Epistles", 4),
    (52, "1 Thessalonians", "1Thess", "NT", "Pauline Epistles", 5),
    (53, "2 Thessalonians", "2Thess", "NT", "Pauline Epistles", 3),
    (54, "1 Timothy", "1Tim", "NT", "Pauline Epistles", 6),
    (55, "2 Timothy", "2Tim", "NT", "Pauline Epistles", 4),
    (56, "Titus", "Titus", "NT", "Pauline Epistles", 3),
    (57, "Philemon", "Phlm", "NT", "Pauline Epistles", 1),
    (58, "Hebrews", "Heb", "NT", "General Epistles", 13),
    (59, "James", "Jas", "NT", "General Epistles", 5),
    (60, "1 Peter", "1Pet", "NT", "General Epistles", 5),
    (61, "2 Peter", "2Pet", "NT", "General Epistles", 3),
    (62, "1 John", "1John", "NT", "General Epistles", 5),
    (63, "2 John", "2John", "NT", "General Epistles", 1),
    (64, "3 John", "3John", "NT", "General Epistles", 1),
    (65, "Jude", "Jude", "NT", "General Epistles", 1),
    (66, "Revelation", "Rev", "NT", "Prophecy", 22),
]

LANG_MAP = {
    "AF-": ("af", "Afrikaans"),
    "EN-": ("en", "English"),
    "FR-": ("fr", "French"),
    "HA-": ("ha", "Hausa"),
    "HI-": ("hi", "Hindi"),
    "PT-": ("pt", "Portuguese"),
    "SW-": ("sw", "Swahili"),
}

STRONGS_RE = re.compile(r"\{[HG0-9\(\)]+\}")
WHITESPACE_RE = re.compile(r"\s+")


def clean_verse_text(raw: str) -> str:
    txt = STRONGS_RE.sub("", raw)
    txt = txt.replace("¶", "")
    txt = WHITESPACE_RE.sub(" ", txt).strip()
    return txt


def detect_language(rel_path: str):
    top_dir = rel_path.split(os.sep)[0]
    for prefix, lang in LANG_MAP.items():
        if top_dir.startswith(prefix):
            return lang
    return ("en", "English")


def parse_csv_file(filepath: str):
    with open(filepath, "r", encoding="utf-8-sig", newline="") as f:
        reader = csv.reader(f)
        rows = list(reader)

    version_name = rows[0][0].strip() if rows and rows[0] else os.path.basename(filepath)
    copyright_text = rows[3][0].strip() if len(rows) > 3 and rows[3] else ""

    header_idx = None
    for idx, r in enumerate(rows[:15]):
        if r and r[0].strip() == "Verse ID":
            header_idx = idx
            break
    if header_idx is None:
        raise ValueError(f"Could not find CSV header in {filepath}")

    verses = []
    book_names = {}
    book_chapters = {}
    seen_keys = set()

    for r in rows[header_idx + 1 :]:
        if len(r) < 6:
            continue
        book_name = r[1].strip()
        try:
            book_num = int(r[2])
            chapter = int(r[3])
            verse_num = int(r[4])
        except ValueError:
            continue
        text = r[5].strip()
        if not text:
            continue

        key = (book_num, chapter, verse_num)
        if key in seen_keys:
            continue
        seen_keys.add(key)

        clean_txt = clean_verse_text(text)
        verses.append((book_num, chapter, verse_num, text, clean_txt))

        if book_num not in book_names:
            book_names[book_num] = book_name
        if chapter > book_chapters.get(book_num, 0):
            book_chapters[book_num] = chapter

    return version_name, copyright_text, verses, book_names, book_chapters


def seed_canonical_books(cur):
    execute_values(
        cur,
        """
        INSERT INTO bible_books (book_number, canonical_name, abbreviation, testament, book_group, chapter_count)
        VALUES %s
        ON CONFLICT (book_number) DO UPDATE SET
            canonical_name = EXCLUDED.canonical_name,
            abbreviation = EXCLUDED.abbreviation,
            testament = EXCLUDED.testament,
            book_group = EXCLUDED.book_group,
            chapter_count = EXCLUDED.chapter_count
        """,
        CANONICAL_BOOKS,
    )


def seed_daily_verses(cur):
    daily_data = [
        (1, 50, 4, 13, "Strength in Christ", "God's strength is made perfect when we rely on Him daily rather than our own limited power.", "Lord, grant me Your strength for every task and challenge I face today."),
        (2, 43, 3, 16, "God's Unconditional Love", "The gospel begins and stands on the love of God demonstrated through giving His Son.", "Thank You Father for loving the world and giving Jesus for my salvation."),
        (3, 20, 3, 5, "Trusting God's Wisdom", "True wisdom is surrendering our own understanding and trusting God's faithful guidance.", "Lord, help me trust You with my whole heart and lean not on my own understanding."),
        (4, 19, 23, 1, "The Good Shepherd", "Because the Lord is our Shepherd, we never walk alone or lack what we truly need.", "Jesus, my Shepherd, lead me beside still waters and restore my soul today."),
        (5, 45, 8, 28, "God's Sovereign Purpose", "Even in seasons we cannot understand, God is weaving every circumstance for eternal good.", "Father, I trust that You are working all things together for good in my life."),
        (6, 24, 29, 11, "Hope and a Future", "God's plans for His people are rooted in peace, purpose, and enduring hope.", "Lord, anchor my heart in the hope and future You have prepared for me."),
        (7, 23, 40, 31, "Renewed Strength", "Waiting on the Lord is not passive; it is active trust that renews spiritual endurance.", "Renew my strength today, Lord, so I can run without growing weary."),
        (8, 6, 1, 9, "Courage in God's Presence", "Courage does not come from the absence of fear, but from knowing God goes with us.", "Give me courage today, knowing You are with me wherever I go."),
        (9, 19, 119, 105, "Light for the Path", "God's Word illuminates our next step even when the distant horizon looks unclear.", "Let Your Word be a lamp to my feet and a light to my path today."),
        (10, 40, 6, 33, "Kingdom Priorities", "When we put God's Kingdom first, earthly anxieties lose their grip on our hearts.", "Help me seek Your Kingdom and righteousness above everything else today."),
        (11, 50, 4, 6, "Peace Over Anxiety", "Prayer with thanksgiving is God's antidote to worry and restless thoughts.", "I bring my worries to You in prayer and receive Your peace that guards my heart."),
        (12, 45, 12, 2, "Renewed Mind", "Spiritual transformation begins when Scripture reshapes how we think and discern.", "Transform me by renewing my mind through Your Word today."),
        (13, 49, 2, 8, "Saved by Grace", "Salvation is a gift of grace through faith, leaving no room for pride and every reason for gratitude.", "Thank You for Your amazing grace that saved me and called me Yours."),
        (14, 19, 46, 1, "Ever-Present Help", "God is not distant in trouble; He is our immediate refuge and unfailing strength.", "Be my refuge and strength today, Lord, in every moment of need."),
        (15, 58, 11, 1, "Confidence in Faith", "Biblical faith is confident assurance in God's character and promises.", "Strengthen my faith to trust what You have promised even before I see it."),
        (16, 48, 5, 22, "Fruit of the Spirit", "A life yielded to the Spirit naturally produces love, joy, peace, and gentleness.", "Holy Spirit, cultivate Your fruit in my words and actions today."),
        (17, 51, 3, 23, "Working for the Lord", "Every ordinary task becomes worship when done wholeheartedly as unto Christ.", "May everything I do today honor You with excellence and joy."),
        (18, 59, 1, 5, "Asking for Wisdom", "God generously gives wisdom to anyone who asks Him in faith without doubting.", "Lord, I ask for Your wisdom for every decision I must make today."),
        (19, 60, 5, 7, "Casting Cares on God", "We can release our heaviest burdens because the Creator genuinely cares for us.", "I cast every anxiety on You today, trusting Your tender care."),
        (20, 40, 11, 28, "Rest for the Weary", "Jesus invites the exhausted to lay down heavy burdens and find true rest in Him.", "Jesus, I come to You for rest and peace for my soul."),
        (21, 19, 27, 1, "Fearless Trust", "When the Lord is our light and salvation, fear loses its authority over us.", "You are my light and my salvation; whom shall I fear today?"),
        (22, 43, 14, 6, "The Way, Truth, and Life", "Jesus is not merely a guide to truth; He is the living Truth and the way to the Father.", "Keep my eyes fixed on Jesus, the Way, the Truth, and the Life."),
        (23, 47, 5, 17, "New Creation", "In Christ, our past no longer defines us; we walk in the newness of life.", "Thank You for making me a new creation in Christ."),
        (24, 25, 3, 22, "New Mercies Every Morning", "Each sunrise brings fresh compassion and unfailing faithfulness from God.", "Thank You for Your mercies that are new every morning."),
        (25, 45, 5, 8, "Love Demonstrated", "Christ's love was proven at the cross before we ever earned or deserved it.", "Fill my heart with gratitude for Christ's sacrificial love."),
        (26, 20, 18, 10, "Strong Tower", "The name of the Lord is a place of safety and strength for the righteous.", "I run to You today as my strong tower and place of safety."),
        (27, 19, 139, 14, "Fearfully and Wonderfully Made", "Every human life is intentionally crafted by God with dignity and purpose.", "Thank You for creating me with purpose and knowing me completely."),
        (28, 43, 8, 32, "Freedom in Truth", "Knowing and walking in God's truth brings genuine spiritual freedom.", "Lead me deeper into Your truth that sets me free."),
        (29, 55, 1, 7, "Spirit of Power and Love", "God equips believers with power, love, and a sound mind rather than fear.", "Replace every spirit of fear with Your power, love, and sound mind."),
        (30, 19, 34, 8, "Taste and See", "God invites us to personally experience His goodness and faithfulness.", "Help me recognize and celebrate Your goodness in my life today."),
    ]
    # Expand across 366 days cyclically so every day of the year has a verse
    rows = []
    for day in range(1, 367):
        item = daily_data[(day - 1) % len(daily_data)]
        rows.append((day, item[1], item[2], item[3], item[4], item[5], item[6]))

    execute_values(
        cur,
        """
        INSERT INTO daily_verses (day_of_year, book_number, chapter, verse, theme, reflection, prayer_point)
        VALUES %s
        ON CONFLICT (day_of_year) DO UPDATE SET
            book_number = EXCLUDED.book_number,
            chapter = EXCLUDED.chapter,
            verse = EXCLUDED.verse,
            theme = EXCLUDED.theme,
            reflection = EXCLUDED.reflection,
            prayer_point = EXCLUDED.prayer_point
        """,
        rows,
    )


def seed_reading_plans(cur):
    plans = [
        ("7-days-forgiveness", "7 Days of Forgiveness", "Discover God's heart for mercy, reconciliation, and letting go of bitterness.", 7, "Spiritual Growth", False),
        ("21-days-prayer", "21 Days of Prayer", "Build a consistent daily prayer life through Psalms, the Gospels, and the Epistles.", 21, "Prayer", False),
        ("30-days-faith", "30 Days of Faith", "Walk through foundational chapters on faith, courage, and trusting God's promises.", 30, "Faith", False),
        ("30-days-wisdom", "30 Days of Wisdom", "Read through Proverbs and James to gain practical biblical wisdom for everyday life.", 30, "Wisdom", False),
        ("nt-90-days", "New Testament in 90 Days", "Journey through all 27 books of the New Testament in three chapters a day.", 90, "Bible Journey", False),
    ]
    execute_values(
        cur,
        """
        INSERT INTO reading_plans (slug, title, description, duration_days, category, is_premium)
        VALUES %s
        ON CONFLICT (slug) DO UPDATE SET
            title = EXCLUDED.title,
            description = EXCLUDED.description,
            duration_days = EXCLUDED.duration_days,
            category = EXCLUDED.category
        """,
        plans,
    )

    cur.execute("SELECT id, slug FROM reading_plans")
    plan_ids = {slug: pid for pid, slug in cur.fetchall()}

    day_rows = []
    # 7 Days of Forgiveness
    forgiveness_days = [
        (1, "The Heart of Mercy", 19, 103, 103, "Reflect on how far God removes our transgressions from us."),
        (2, "Forgive as You Are Forgiven", 40, 18, 18, "Consider the parable of the unmerciful servant."),
        (3, "Love Your Enemies", 42, 6, 6, "Jesus calls us to a radical love that blesses those who hurt us."),
        (4, "Joseph's Example", 1, 50, 50, "See how Joseph chose grace over revenge toward his brothers."),
        (5, "No Condemnation", 45, 8, 8, "Receive God's grace in Christ so you can extend it freely."),
        (6, "Putting on Compassion", 51, 3, 3, "Clothe yourself with compassion, kindness, and forgiveness."),
        (7, "Restoring Relationships", 49, 4, 4, "Be kind and tenderhearted, forgiving one another just as God forgave you."),
    ]
    for d in forgiveness_days:
        day_rows.append((plan_ids["7-days-forgiveness"], *d))

    # 30 Days of Wisdom (Proverbs 1..30)
    for d in range(1, 31):
        day_rows.append((plan_ids["30-days-wisdom"], d, f"Proverbs Chapter {d}", 20, d, d, f"Meditate on one key verse from Proverbs {d} today."))

    # 21 Days of Prayer
    prayer_readings = [
        (19, 23), (19, 27), (19, 51), (19, 91), (19, 121), (19, 139), (19, 145),
        (40, 6), (40, 7), (42, 11), (42, 18), (43, 15), (43, 17), (45, 8),
        (49, 1), (49, 3), (49, 6), (50, 4), (51, 1), (59, 5), (62, 5),
    ]
    for idx, (bk, ch) in enumerate(prayer_readings, start=1):
        day_rows.append((plan_ids["21-days-prayer"], idx, f"Prayer Focus Day {idx}", bk, ch, ch, "Spend 5 minutes praying through this chapter."))

    # 30 Days of Faith
    faith_readings = [
        (1, 12), (1, 15), (2, 14), (6, 1), (9, 17), (19, 27), (19, 46), (23, 40), (23, 41), (27, 3),
        (27, 6), (40, 8), (40, 14), (40, 17), (41, 9), (41, 11), (42, 1), (42, 7), (43, 11), (43, 20),
        (44, 4), (45, 4), (45, 10), (47, 5), (48, 2), (49, 2), (50, 4), (58, 11), (58, 12), (59, 2),
    ]
    for idx, (bk, ch) in enumerate(faith_readings, start=1):
        day_rows.append((plan_ids["30-days-faith"], idx, f"Faith Journey Day {idx}", bk, ch, ch, "Notice how faith leads to obedient action."))

    # NT in 90 Days (distribute NT chapters across 90 days)
    nt_chapters = [(bn, ch) for bn, _, _, test, _, ch_cnt in CANONICAL_BOOKS if test == "NT" for ch in range(1, ch_cnt + 1)]
    per_day = max(1, len(nt_chapters) // 90)
    for d in range(1, 91):
        start_i = (d - 1) * per_day
        end_i = len(nt_chapters) - 1 if d == 90 else min(len(nt_chapters) - 1, start_i + per_day - 1)
        bk_start, ch_start = nt_chapters[start_i]
        bk_end, ch_end = nt_chapters[end_i]
        end_ch = ch_end if bk_end == bk_start else ch_start
        day_rows.append((plan_ids["nt-90-days"], d, f"NT Day {d}", bk_start, ch_start, end_ch, "Read attentively and note one truth to apply."))

    execute_values(
        cur,
        """
        INSERT INTO reading_plan_days (plan_id, day_number, title, book_number, start_chapter, end_chapter, devotional_note)
        VALUES %s
        ON CONFLICT (plan_id, day_number) DO UPDATE SET
            title = EXCLUDED.title,
            book_number = EXCLUDED.book_number,
            start_chapter = EXCLUDED.start_chapter,
            end_chapter = EXCLUDED.end_chapter,
            devotional_note = EXCLUDED.devotional_note
        """,
        day_rows,
    )


def seed_quiz_questions(cur):
    cur.execute("SELECT COUNT(*) FROM quiz_questions")
    if cur.fetchone()[0] > 0:
        return

    questions = [
        ("OT", "easy", "Who built the ark according to the Book of Genesis?", ["Moses", "Noah", "Abraham", "David"], 1, "Genesis 6:14", "God instructed Noah to build an ark of gopher wood to save his family and the animals from the flood."),
        ("OT", "easy", "Which shepherd boy defeated Goliath with a sling and a stone?", ["Solomon", "Jonathan", "David", "Saul"], 2, "1 Samuel 17:49", "David trusted the Lord of hosts and struck Goliath with a single stone from his sling."),
        ("OT", "medium", "Which prophet was swallowed by a great fish after fleeing from Nineveh?", ["Elijah", "Elisha", "Jonah", "Amos"], 2, "Jonah 1:17", "Jonah fled toward Tarshish, was thrown into the sea, and spent three days and nights in the belly of a great fish."),
        ("OT", "medium", "Which queen risked her life to save the Jewish people in Persia?", ["Ruth", "Esther", "Deborah", "Hannah"], 1, "Esther 4:16", "Esther went before King Ahasuerus uninvited, saying, 'If I perish, I perish.'"),
        ("OT", "hard", "Who was the king and priest of Salem who blessed Abraham?", ["Melchizedek", "Jethro", "Abimelech", "Balaam"], 0, "Genesis 14:18", "Melchizedek king of Salem brought out bread and wine and blessed Abram as priest of God Most High."),
        ("NT", "easy", "In which town was Jesus born?", ["Nazareth", "Jerusalem", "Bethlehem", "Capernaum"], 2, "Matthew 2:1", "Jesus was born in Bethlehem of Judea during the days of King Herod, fulfilling Micah 5:2."),
        ("NT", "easy", "How many disciples did Jesus choose as His apostles?", ["7", "10", "12", "70"], 2, "Mark 3:14", "Jesus appointed twelve apostles to be with Him and to be sent out to preach."),
        ("NT", "medium", "Who wrote the majority of the New Testament epistles?", ["Peter", "John", "Paul", "James"], 2, "Romans 1:1", "The Apostle Paul wrote thirteen letters included in the New Testament."),
        ("NT", "medium", "Which tax collector climbed a sycamore tree to see Jesus?", ["Matthew", "Zacchaeus", "Nicodemus", "Cornelius"], 1, "Luke 19:4", "Zacchaeus ran ahead and climbed a sycamore-fig tree in Jericho to see Jesus."),
        ("NT", "hard", "On which island was John when he received the Revelation?", ["Cyprus", "Crete", "Patmos", "Malta"], 2, "Revelation 1:9", "John was on the island called Patmos because of the word of God and the testimony of Jesus."),
        ("Characters", "easy", "Who led the Israelites out of Egypt and received the Ten Commandments?", ["Joshua", "Aaron", "Moses", "Caleb"], 2, "Exodus 20:1", "Moses led Israel out of Egypt and received the law at Mount Sinai."),
        ("Characters", "medium", "Which disciple walked on water toward Jesus before beginning to sink?", ["John", "Andrew", "Peter", "Thomas"], 2, "Matthew 14:29", "Peter stepped out of the boat and walked on the water toward Jesus until he feared the wind."),
        ("Characters", "medium", "Who was thrown into a den of lions for continuing to pray to God?", ["Shadrach", "Daniel", "Jeremiah", "Ezekiel"], 1, "Daniel 6:16", "Daniel prayed three times a day despite the king's decree, and God shut the lions' mouths."),
        ("Verses", "easy", "Complete the verse: 'For God so loved the world, that he gave his only begotten ___'", ["Word", "Son", "Spirit", "Peace"], 1, "John 3:16", "John 3:16 declares God's gift of His only begotten Son so that believers have eternal life."),
        ("Verses", "easy", "Complete the verse: 'The LORD is my ___; I shall not want.'", ["King", "Rock", "Shepherd", "Shield"], 2, "Psalm 23:1", "Psalm 23 opens with David's confession of trust in the Lord as his Shepherd."),
        ("Verses", "medium", "Where is the verse 'I can do all things through Christ which strengtheneth me' found?", ["Romans 8:28", "Philippians 4:13", "Ephesians 2:8", "Galatians 5:22"], 1, "Philippians 4:13", "Paul wrote Philippians 4:13 while speaking about contentment in every circumstance."),
        ("General", "easy", "How many books are in the Protestant Christian Bible (OT + NT)?", ["60", "64", "66", "73"], 2, "Bible Overview", "There are 39 books in the Old Testament and 27 books in the New Testament, totaling 66 books."),
        ("General", "medium", "Which book of the Bible has the most chapters (150)?", ["Genesis", "Isaiah", "Psalms", "Proverbs"], 2, "Psalms", "The Book of Psalms contains 150 chapters of prayers, hymns, and praises."),
    ]
    rows = [(c, d, q, json.dumps(opts), ci, ref, exp) for c, d, q, opts, ci, ref, exp in questions]
    execute_values(
        cur,
        """
        INSERT INTO quiz_questions (category, difficulty, question, options, correct_index, reference, explanation)
        VALUES %s
        """,
        rows,
    )


def main():
    t0 = time.time()
    conn = psycopg2.connect(
        host=DB_HOST,
        port=DB_PORT,
        dbname=DB_NAME,
        user=DB_USER,
        password=DB_PASSWORD or None,
    )
    conn.autocommit = False

    try:
        with conn.cursor() as cur:
            print("Seeding canonical 66 books...")
            seed_canonical_books(cur)
            conn.commit()

            csv_files = []
            for dirpath, _, filenames in os.walk(TRUTH_DIR):
                for fname in sorted(filenames):
                    if fname.lower().endswith(".csv"):
                        csv_files.append(os.path.join(dirpath, fname))

            print(f"Found {len(csv_files)} CSV files in {TRUTH_DIR}")
            total_verses = 0

            for filepath in sorted(csv_files):
                rel = os.path.relpath(filepath, TRUTH_DIR)
                code = os.path.splitext(os.path.basename(filepath))[0].lower()
                lang_code, lang_name = detect_language(rel)

                version_name, copyright_text, verses, book_names, book_chapters = parse_csv_file(filepath)
                if not verses:
                    print(f"Skipping empty file: {rel}")
                    continue

                min_book = min(book_names.keys())
                testament_scope = "NT" if min_book >= 40 else "FULL"
                has_strongs = "strong" in code or "asvs" in code
                is_default = code == "kjvpce"

                cur.execute(
                    """
                    INSERT INTO bible_versions (code, name, language_code, language_name, copyright, has_strongs, testament_scope, is_default)
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (code) DO UPDATE SET
                        name = EXCLUDED.name,
                        language_code = EXCLUDED.language_code,
                        language_name = EXCLUDED.language_name,
                        copyright = EXCLUDED.copyright,
                        has_strongs = EXCLUDED.has_strongs,
                        testament_scope = EXCLUDED.testament_scope,
                        is_default = EXCLUDED.is_default
                    RETURNING id
                    """,
                    (code, version_name, lang_code, lang_name, copyright_text, has_strongs, testament_scope, is_default),
                )
                version_id = cur.fetchone()[0]

                book_name_rows = [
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
                    book_name_rows,
                )

                # Skip verse insert if this version already has exact same verse count
                cur.execute("SELECT COUNT(*) FROM bible_verses WHERE version_id = %s", (version_id,))
                existing_count = cur.fetchone()[0]
                if existing_count == len(verses):
                    print(f"  [OK] {code} ({lang_name}): already has {existing_count} verses")
                    total_verses += existing_count
                    conn.commit()
                    continue

                cur.execute("DELETE FROM bible_verses WHERE version_id = %s", (version_id,))
                verse_rows = [
                    (version_id, bnum, ch, vnum, txt, clean_txt)
                    for (bnum, ch, vnum, txt, clean_txt) in verses
                ]
                execute_values(
                    cur,
                    """
                    INSERT INTO bible_verses (version_id, book_number, chapter, verse, text, clean_text)
                    VALUES %s
                    """,
                    verse_rows,
                    page_size=5000,
                )
                conn.commit()
                total_verses += len(verse_rows)
                print(f"  [IMPORTED] {code} ({lang_name} - {version_name}): {len(verse_rows)} verses")

            print("Seeding daily verses, reading plans, and quiz questions...")
            seed_daily_verses(cur)
            seed_reading_plans(cur)
            seed_quiz_questions(cur)
            conn.commit()

            print(f"Done in {time.time() - t0:.2f}s! Total verses in bible_db: {total_verses}")
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    main()
