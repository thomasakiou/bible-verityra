import json
import os
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

# 66 canonical books with chapter counts (matching import_bibles.py)
BOOK_CHAPTERS = [
    (1, 50), (2, 40), (3, 27), (4, 36), (5, 34), (6, 24), (7, 21), (8, 4),
    (9, 31), (10, 24), (11, 22), (12, 25), (13, 29), (14, 36), (15, 10), (16, 13),
    (17, 10), (18, 42), (19, 150), (20, 31), (21, 12), (22, 8), (23, 66), (24, 52),
    (25, 5), (26, 48), (27, 12), (28, 14), (29, 3), (30, 9), (31, 1), (32, 4),
    (33, 7), (34, 3), (35, 3), (36, 3), (37, 2), (38, 14), (39, 4),
    (40, 28), (41, 16), (42, 24), (43, 21), (44, 28), (45, 16), (46, 16), (47, 13),
    (48, 6), (49, 6), (50, 4), (51, 4), (52, 5), (53, 3), (54, 6), (55, 4),
    (56, 3), (57, 1), (58, 13), (59, 5), (60, 5), (61, 3), (62, 5), (63, 1),
    (64, 1), (65, 1), (66, 22),
]

CHARACTERS = [
    (
        "david",
        "David",
        "Faith, courage and leadership",
        "Born the youngest son of Jesse in Bethlehem, David began as a shepherd boy, defeated Goliath by trusting God, and rose to become Israel's greatest king and psalmist.",
        "Lived c. 1040–970 BC during Israel's transition from tribal judges to a united monarchy centered in Jerusalem.",
        [
            {"reference": "1 Samuel 17:45", "book_number": 9, "chapter": 17, "verse": 45, "summary": "David confronts Goliath in the name of the Lord."},
            {"reference": "Psalm 23:1", "book_number": 19, "chapter": 23, "verse": 1, "summary": "The Lord is my shepherd."},
            {"reference": "Psalm 51:10", "book_number": 19, "chapter": 51, "verse": 10, "summary": "David's prayer of repentance: Create in me a clean heart."},
        ],
        ["Anointed by Samuel as a youth", "Defeated Goliath in the Valley of Elah", "Spared King Saul's life twice in the wilderness", "United Israel and brought the Ark to Jerusalem", "Repented deeply after sin with Bathsheba"],
        ["Courageous faith in impossible odds", "Deep heart of worship and repentance", "Loyal friendship and mercy toward enemies"],
        ["Impulsive temptation and moral failure (Bathsheba)", "Passivity in disciplining his own sons"],
        ["God looks at the heart, not outward status.", "True repentance restores fellowship with God even after grave failure.", "Private faithfulness as a shepherd prepares us for public leadership."],
    ),
    (
        "moses",
        "Moses",
        "Leadership and obedience",
        "Rescued from the Nile as an infant and raised in Pharaoh's palace, Moses fled to Midian, encountered God at the burning bush, and led Israel out of Egypt to the border of the Promised Land.",
        "Lived during Egypt's New Kingdom period (c. 15th–13th century BC), mediating the Mosaic Covenant at Mount Sinai.",
        [
            {"reference": "Exodus 3:14", "book_number": 2, "chapter": 3, "verse": 14, "summary": "God reveals Himself as I AM."},
            {"reference": "Exodus 14:13", "book_number": 2, "chapter": 14, "verse": 13, "summary": "Stand still and see the salvation of the Lord."},
            {"reference": "Deuteronomy 6:4-5", "book_number": 5, "chapter": 6, "verse": 4, "summary": "The Shema: Love the Lord with all your heart."},
        ],
        ["Saved from the Nile by Pharaoh's daughter", "Called by God at the burning bush", "Confronted Pharaoh through the ten plagues", "Parted the Red Sea", "Received the Ten Commandments on Mount Sinai"],
        ["Humility and meekness before God", "Interceding faithfully for a rebellious people", "Obedience to God's detailed instructions"],
        ["Self-doubt and excuses when first called", "Anger at Meribah when striking the rock instead of speaking to it"],
        ["God equips the hesitant when they obey.", "Leadership means interceding for people even when they frustrate you.", "Obedience in small things matters to God."],
    ),
    (
        "joseph",
        "Joseph",
        "Patience and forgiveness",
        "Favored by his father Jacob and betrayed by his jealous brothers, Joseph was sold into slavery in Egypt, falsely imprisoned, and later elevated to prime minister to save nations from famine.",
        "Set in Middle Kingdom / Second Intermediate Period Egypt (c. 1900–1700 BC), bridging the Patriarchs to Israel's sojourn in Egypt.",
        [
            {"reference": "Genesis 39:9", "book_number": 1, "chapter": 39, "verse": 9, "summary": "Joseph resists temptation out of reverence for God."},
            {"reference": "Genesis 50:20", "book_number": 1, "chapter": 50, "verse": 20, "summary": "You meant evil against me, but God meant it for good."},
        ],
        ["Given the coat of many colors and prophetic dreams", "Sold into slavery by his brothers", "Fled Potiphar's wife's temptation and was imprisoned", "Interpreted Pharaoh's dreams and became ruler of Egypt", "Forgave and reconciled with his brothers"],
        ["Unwavering moral integrity in private", "Administrative wisdom and diligence", "Extraordinary grace and forgiveness"],
        ["Youthful lack of tact when sharing his dreams with his brothers"],
        ["God's presence is with you even in a pit or prison.", "Integrity when no one is watching honors God.", "Forgiveness releases bitterness and recognizes God's sovereignty."],
    ),
    (
        "esther",
        "Esther",
        "Courage and purpose",
        "An orphaned Jewish young woman raised by her cousin Mordecai, Esther became queen of Persia and risked her life to expose Haman's plot and rescue her people from genocide.",
        "Set in Susa, capital of the Persian Empire under King Ahasuerus (Xerxes I, c. 486–465 BC).",
        [
            {"reference": "Esther 4:14", "book_number": 17, "chapter": 4, "verse": 14, "summary": "Who knoweth whether thou art come to the kingdom for such a time as this?"},
            {"reference": "Esther 4:16", "book_number": 17, "chapter": 4, "verse": 16, "summary": "If I perish, I perish."},
        ],
        ["Chosen queen of Persia", "Learned of Haman's decree against the Jews", "Called a three-day fast before approaching the king", "Appeared uninvited before the king and exposed Haman", "Secured deliverance celebrated as Purim"],
        ["Courageous self-sacrifice", "Wisdom, patience, and strategic timing", "Dependence on fasting and community support"],
        ["Initial reluctance to reveal her identity until challenged by Mordecai"],
        ["Your current position may be God's platform for someone else's deliverance.", "Courage is acting rightly even when the outcome is uncertain."],
    ),
    (
        "paul",
        "Paul",
        "Transformation and evangelism",
        "Formerly Saul of Tarsus, a zealous Pharisee who persecuted Christians, Paul encountered the risen Christ on the road to Damascus and became the foremost apostle to the Gentiles, authoring 13 New Testament letters.",
        "Lived c. AD 5–67 across the Roman Empire—Syria, Asia Minor, Greece, and Rome—during the expansion of the early Church.",
        [
            {"reference": "Acts 9:4-5", "book_number": 44, "chapter": 9, "verse": 4, "summary": "Saul encounters Jesus on the road to Damascus."},
            {"reference": "Philippians 4:13", "book_number": 50, "chapter": 4, "verse": 13, "summary": "I can do all things through Christ which strengtheneth me."},
            {"reference": "2 Timothy 4:7", "book_number": 55, "chapter": 4, "verse": 7, "summary": "I have fought a good fight, I have finished my course."},
        ],
        ["Conversion on the Damascus road", "Three missionary journeys across the Mediterranean", "Established churches in Philippi, Corinth, Ephesus, and Thessalonica", "Imprisoned in Caesarea and Rome while writing epistles"],
        ["Relentless devotion to Christ and the Gospel", "Deep theological clarity", "Endurance through suffering and imprisonment"],
        ["Pre-conversion zealotry and harshness (e.g., sharp disagreement over John Mark)"],
        ["No past is beyond God's transforming grace.", "Contentment in Christ outlasts every earthly circumstance."],
    ),
    (
        "peter",
        "Peter",
        "Faith, failure and restoration",
        "A fisherman from Galilee called by Jesus to be a fisher of men, Peter walked on water, confessed Jesus as the Christ, denied Him three times, and was lovingly restored to lead the early Church at Pentecost.",
        "Lived c. 1 BC–AD 64 in Galilee, Jerusalem, Antioch, and Rome, bridging Jesus' earthly ministry to the birth of the Church.",
        [
            {"reference": "Matthew 16:16", "book_number": 40, "chapter": 16, "verse": 16, "summary": "Thou art the Christ, the Son of the living God."},
            {"reference": "John 21:17", "book_number": 43, "chapter": 21, "verse": 17, "summary": "Jesus restores Peter: Feed my sheep."},
            {"reference": "1 Peter 5:7", "book_number": 60, "chapter": 5, "verse": 7, "summary": "Casting all your care upon him; for he careth for you."},
        ],
        ["Left his fishing nets to follow Jesus", "Walked on water toward Jesus", "Denied Jesus three times before the crucifixion", "Restored by the risen Jesus by the Sea of Galilee", "Preached at Pentecost where 3,000 believed"],
        ["Boldness and eagerness to step out in faith", "Teachable spirit after failure", "Courageous preaching in the face of persecution"],
        ["Impulsiveness and fear of human opinion at critical moments"],
        ["Failure is not final when you return to Jesus.", "God uses restored people to strengthen others."],
    ),
]

TIMELINE_EVENTS = [
    (1, "Beginnings", "Creation", "Creation of the World", "God creates the heavens, the earth, and humanity in His image.", "Genesis 1:1", 1, 1),
    (2, "Beginnings", "Ancient Era", "The Flood & Noah's Covenant", "God preserves Noah's family and establishes a covenant with all creation.", "Genesis 6:14", 1, 6),
    (3, "Patriarchs", "c. 2091 BC", "The Call of Abraham", "God calls Abraham to leave Ur and promises to bless all nations through his offspring.", "Genesis 12:1-3", 1, 12),
    (4, "Exodus", "c. 1446 BC", "The Exodus & Mount Sinai", "God delivers Israel from Egypt through Moses and gives the Ten Commandments.", "Exodus 20:1-17", 2, 20),
    (5, "Kingdom", "c. 1010 BC", "Reign of King David", "David unites Israel, establishes Jerusalem, and composes Psalms of worship.", "2 Samuel 7:16", 10, 7),
    (6, "Exile & Return", "c. 478 BC", "Queen Esther Saves Israel", "In Persia, Esther risks her life to rescue the Jewish people.", "Esther 4:14", 17, 4),
    (7, "Gospels", "c. 4 BC – AD 30", "Birth, Ministry & Resurrection of Jesus", "Jesus Christ brings salvation, dies on the cross, and rises on the third day.", "John 3:16", 43, 3),
    (8, "Early Church", "c. AD 30", "Pentecost & Birth of the Church", "The Holy Spirit fills the believers in Jerusalem and Peter preaches the Gospel.", "Acts 2:1-4", 44, 2),
    (9, "Early Church", "c. AD 46–62", "Paul's Missionary Journeys", "The Gospel spreads across Asia Minor, Greece, and Rome.", "Acts 13:2-3", 44, 13),
    (10, "Prophecy", "c. AD 95", "John's Revelation on Patmos", "Jesus reveals His ultimate victory and the New Heaven and New Earth.", "Revelation 21:1-4", 66, 21),
]

CHARACTER_QUIZZES = [
    ("Character:David", "easy", "What weapon did David use to defeat Goliath?", ["A bronze sword", "A sling and a stone", "A spear", "A bow and arrow"], 1, "1 Samuel 17:49", "David trusted God and struck Goliath with a single stone from his sling."),
    ("Character:Moses", "easy", "How did God first speak to Moses to call him back to Egypt?", ["In a dream", "Through a burning bush", "By a prophet", "On stone tablets"], 1, "Exodus 3:2-4", "The angel of the Lord appeared to Moses in a flame of fire out of the midst of a bush."),
    ("Character:Joseph", "medium", "What did Joseph say to his brothers about their betrayal in Genesis 50:20?", ["I will never forget", "God meant it unto good", "Leave Egypt at once", "Pay me back"], 1, "Genesis 50:20", "Joseph recognized God's sovereign purpose to save many lives."),
    ("Character:Esther", "medium", "How many days did Esther ask the Jews in Susa to fast before she approached the king?", ["1 day", "3 days", "7 days", "40 days"], 1, "Esther 4:16", "Esther asked Mordecai and the Jews to fast with her for three days, night and day."),
    ("Character:Paul", "easy", "On the road to which city did Saul encounter the risen Jesus?", ["Jerusalem", "Antioch", "Damascus", "Rome"], 2, "Acts 9:3-5", "A light from heaven shone around Saul as he approached Damascus."),
    ("Character:Peter", "easy", "How many times did Jesus ask Peter 'Lovest thou me?' when restoring him?", ["Once", "Twice", "Three times", "Seven times"], 2, "John 21:15-17", "Jesus restored Peter three times, mirroring Peter's three denials."),
]


def main():
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            # 1. Extend daily_verses columns
            cur.execute("ALTER TABLE daily_verses ADD COLUMN IF NOT EXISTS devotional TEXT NOT NULL DEFAULT '';")
            cur.execute("ALTER TABLE daily_verses ADD COLUMN IF NOT EXISTS daily_confession TEXT NOT NULL DEFAULT '';")
            cur.execute("ALTER TABLE daily_verses ADD COLUMN IF NOT EXISTS practical_action TEXT NOT NULL DEFAULT '';")

            # Populate devotional, confession, and practical_action for all existing daily_verses
            cur.execute("SELECT id, theme, reflection FROM daily_verses")
            for dv_id, theme, reflection in cur.fetchall():
                devotional = (
                    f"Today's focus is {theme}. {reflection} "
                    f"Take a quiet moment to read the surrounding chapter and invite the Holy Spirit to apply this truth to your day."
                )
                confession = f"I declare that God's Word is alive in me today. I walk in {theme.lower()} through Christ who strengthens me."
                action = f"Practice {theme.lower()} today by encouraging one person with a kind word or prayer."
                cur.execute(
                    """
                    UPDATE daily_verses
                    SET devotional = %s, daily_confession = %s, practical_action = %s
                    WHERE id = %s
                    """,
                    (devotional, confession, action, dv_id),
                )

            # 2. Create spiritual_journal_entries, bible_characters, bible_timeline_events
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS spiritual_journal_entries (
                    id SERIAL PRIMARY KEY,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    entry_type VARCHAR(32) NOT NULL CHECK (entry_type IN ('personal_prayer', 'testimony', 'lesson', 'reflection', 'prayer_request')),
                    title VARCHAR(200) NOT NULL,
                    content TEXT NOT NULL,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                """
            )
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS bible_characters (
                    id SERIAL PRIMARY KEY,
                    slug VARCHAR(64) UNIQUE NOT NULL,
                    name VARCHAR(80) NOT NULL,
                    learning_experience VARCHAR(160) NOT NULL,
                    biography TEXT NOT NULL,
                    historical_background TEXT NOT NULL,
                    relevant_passages JSONB NOT NULL,
                    major_events JSONB NOT NULL,
                    strengths JSONB NOT NULL,
                    weaknesses JSONB NOT NULL,
                    modern_lessons JSONB NOT NULL
                );
                """
            )
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS bible_timeline_events (
                    id SERIAL PRIMARY KEY,
                    order_index INTEGER NOT NULL UNIQUE,
                    era VARCHAR(64) NOT NULL,
                    approx_date VARCHAR(64) NOT NULL,
                    title VARCHAR(160) NOT NULL,
                    description TEXT NOT NULL,
                    reference VARCHAR(80) NOT NULL,
                    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number),
                    chapter SMALLINT NOT NULL
                );
                """
            )

            # 3. Seed Characters
            char_rows = [
                (
                    slug, name, exp, bio, hist,
                    json.dumps(passages), json.dumps(events), json.dumps(strengths), json.dumps(weaknesses), json.dumps(lessons)
                )
                for slug, name, exp, bio, hist, passages, events, strengths, weaknesses, lessons in CHARACTERS
            ]
            execute_values(
                cur,
                """
                INSERT INTO bible_characters (slug, name, learning_experience, biography, historical_background, relevant_passages, major_events, strengths, weaknesses, modern_lessons)
                VALUES %s
                ON CONFLICT (slug) DO UPDATE SET
                    name = EXCLUDED.name,
                    learning_experience = EXCLUDED.learning_experience,
                    biography = EXCLUDED.biography,
                    historical_background = EXCLUDED.historical_background,
                    relevant_passages = EXCLUDED.relevant_passages,
                    major_events = EXCLUDED.major_events,
                    strengths = EXCLUDED.strengths,
                    weaknesses = EXCLUDED.weaknesses,
                    modern_lessons = EXCLUDED.modern_lessons
                """,
                char_rows,
            )

            # 4. Seed Timeline Events
            execute_values(
                cur,
                """
                INSERT INTO bible_timeline_events (order_index, era, approx_date, title, description, reference, book_number, chapter)
                VALUES %s
                ON CONFLICT (order_index) DO UPDATE SET
                    era = EXCLUDED.era,
                    approx_date = EXCLUDED.approx_date,
                    title = EXCLUDED.title,
                    description = EXCLUDED.description,
                    reference = EXCLUDED.reference,
                    book_number = EXCLUDED.book_number,
                    chapter = EXCLUDED.chapter
                """,
                TIMELINE_EVENTS,
            )

            # 5. Seed Character Quizzes
            for cat, diff, q, opts, ci, ref, exp in CHARACTER_QUIZZES:
                cur.execute("SELECT 1 FROM quiz_questions WHERE question = %s", (q,))
                if not cur.fetchone():
                    cur.execute(
                        "INSERT INTO quiz_questions (category, difficulty, question, options, correct_index, reference, explanation) VALUES (%s,%s,%s,%s,%s,%s,%s)",
                        (cat, diff, q, json.dumps(opts), ci, ref, exp),
                    )

            # 6. Add missing Reading Plans: Entire Bible in 1 Year & 14 Days of Discovering God's Purpose
            extra_plans = [
                ("14-days-purpose", "14 Days of Discovering God's Purpose", "Explore how God calls, equips, and directs His people for meaningful purpose.", 14, "Purpose", False),
                ("bible-one-year", "Read the Entire Bible in One Year", "Journey from Genesis to Revelation across 365 daily readings.", 365, "Bible Journey", False),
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
                extra_plans,
            )

            cur.execute("SELECT id, slug FROM reading_plans WHERE slug IN ('14-days-purpose', 'bible-one-year')")
            pids = {s: pid for pid, s in cur.fetchall()}

            purpose_days = [
                (1, 1, 12, "Called to Be a Blessing"),
                (2, 2, 3, "Called at the Burning Bush"),
                (3, 6, 1, "Courage for Your Assignment"),
                (4, 17, 4, "For Such a Time as This"),
                (5, 19, 139, "Fearfully and Wonderfully Made"),
                (6, 20, 3, "Trusting God's Direction"),
                (7, 23, 6, "Here Am I, Send Me"),
                (8, 24, 29, "Plans for Hope and a Future"),
                (9, 40, 5, "Salt and Light in the World"),
                (10, 43, 15, "Abiding to Bear Fruit"),
                (11, 45, 8, "Called According to His Purpose"),
                (12, 45, 12, "Discovering Your Spiritual Gifts"),
                (13, 49, 2, "Created for Good Works"),
                (14, 50, 3, "Pressing On Toward the Goal"),
            ]
            purpose_rows = [
                (pids["14-days-purpose"], d, title, bk, ch, ch, f"Reflect on how {title} applies to your calling.")
                for d, bk, ch, title in purpose_days
            ]
            execute_values(
                cur,
                """
                INSERT INTO reading_plan_days (plan_id, day_number, title, book_number, start_chapter, end_chapter, devotional_note)
                VALUES %s
                ON CONFLICT (plan_id, day_number) DO UPDATE SET
                    title = EXCLUDED.title, book_number = EXCLUDED.book_number,
                    start_chapter = EXCLUDED.start_chapter, end_chapter = EXCLUDED.end_chapter,
                    devotional_note = EXCLUDED.devotional_note
                """,
                purpose_rows,
            )

            # Distribute all 1,189 chapters across 365 days
            all_chapters = [(bn, ch) for bn, cnt in BOOK_CHAPTERS for ch in range(1, cnt + 1)]
            total_ch = len(all_chapters)
            year_rows = []
            for d in range(1, 366):
                start_i = (d - 1) * total_ch // 365
                end_i = max(start_i, (d * total_ch // 365) - 1)
                bk_s, ch_s = all_chapters[start_i]
                bk_e, ch_e = all_chapters[end_i]
                end_ch = ch_e if bk_e == bk_s else ch_s
                year_rows.append((pids["bible-one-year"], d, f"Day {d} Reading", bk_s, ch_s, end_ch, "Read today's chapters and note one key truth."))
            execute_values(
                cur,
                """
                INSERT INTO reading_plan_days (plan_id, day_number, title, book_number, start_chapter, end_chapter, devotional_note)
                VALUES %s
                ON CONFLICT (plan_id, day_number) DO UPDATE SET
                    title = EXCLUDED.title, book_number = EXCLUDED.book_number,
                    start_chapter = EXCLUDED.start_chapter, end_chapter = EXCLUDED.end_chapter,
                    devotional_note = EXCLUDED.devotional_note
                """,
                year_rows,
            )

            print("Spiritual Academy, Daily Devotional, Journal & 7 Reading Plans seeded successfully!")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
