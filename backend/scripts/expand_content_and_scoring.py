import json
import os
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

EXTRA_CHARACTERS = [
    ("abraham", "Abraham", "Faith and obedience to God's promise", "Called by God to leave Ur for an unknown land, Abraham became the father of all who believe.", "Lived c. 2091–1916 BC across Mesopotamia, Canaan, and Egypt.", [{"reference": "Genesis 12:1-3", "book_number": 1, "chapter": 12, "verse": 1, "summary": "God calls Abram and promises to bless all nations."}, {"reference": "Genesis 15:6", "book_number": 1, "chapter": 15, "verse": 6, "summary": "Abram believed the Lord, and it was counted to him for righteousness."}], ["Left Ur in faith", "Rescued Lot", "Received the covenant of circumcision", "Offered Isaac in obedience on Mount Moriah"], ["Extraordinary faith and hospitality", "Interceded for Sodom"], ["Deceived Pharaoh and Abimelech out of fear"], ["Faith means stepping forward even when you cannot see the whole path."]),
    ("ruth", "Ruth", "Loyalty, humility, and redemption", "A Moabite widow who chose to stay with her Israelite mother-in-law Naomi and became an ancestor of King David and Jesus.", "Set during the period of the Judges (c. 1150 BC) in Moab and Bethlehem.", [{"reference": "Ruth 1:16", "book_number": 8, "chapter": 1, "verse": 16, "summary": "Thy people shall be my people, and thy God my God."}, {"reference": "Ruth 2:12", "book_number": 8, "chapter": 2, "verse": 12, "summary": "Under whose wings thou art come to trust."}], ["Chose Naomi and the God of Israel", "Gleaned in Boaz's fields", "Redeemed by Boaz in Bethlehem"], ["Selfless loyalty and hard work", "Humble integrity"], ["Initially an outsider facing poverty and loss"], ["God weaves ordinary faithfulness into His great redemptive plan."]),
    ("daniel", "Daniel", "Uncompromising integrity and prayer", "Taken captive to Babylon as a youth, Daniel served kings for decades without compromising his devotion to God.", "Lived c. 620–535 BC during the Babylonian and Medo-Persian Empires.", [{"reference": "Daniel 1:8", "book_number": 27, "chapter": 1, "verse": 8, "summary": "Daniel purposed in his heart that he would not defile himself."}, {"reference": "Daniel 6:10", "book_number": 27, "chapter": 6, "verse": 10, "summary": "Daniel knelt and prayed three times a day."}], ["Refused the king's rich food", "Interpreted Nebuchadnezzar's dream", "Interpreted the writing on the wall", "Delivered from the lions' den"], ["Consistent daily prayer", "Courageous conviction in a pagan culture"], ["Faced intense envy from political rivals"], ["Private habits of prayer sustain public courage in times of crisis."]),
    ("elijah", "Elijah", "Boldness against idolatry", "A fearless prophet of the northern kingdom of Israel who confronted King Ahab, called down fire on Mount Carmel, and was taken up in a whirlwind.", "Ministered c. 875–848 BC during the reign of Ahab and Jezebel.", [{"reference": "1 Kings 18:21", "book_number": 11, "chapter": 18, "verse": 21, "summary": "How long halt ye between two opinions?"}, {"reference": "1 Kings 19:12", "book_number": 11, "chapter": 19, "verse": 12, "summary": "After the fire, a still small voice."}], ["Declared drought in Israel", "Fed by ravens and the widow of Zarephath", "Confronted Baal's prophets on Mount Carmel", "Heard God's gentle whisper at Horeb"], ["Fearless prophetic courage", "Prevailing prayer"], ["Fell into deep discouragement and exhaustion after victory"], ["God restores weary servants with rest, food, and His gentle voice."]),
    ("solomon", "Solomon", "Wisdom, worship, and vigilance", "Son of David who asked God for wisdom rather than wealth, built the Jerusalem Temple, and authored Proverbs, Ecclesiastes, and Song of Solomon.", "Reigned c. 970–930 BC at the height of Israel's united kingdom.", [{"reference": "1 Kings 3:9", "book_number": 11, "chapter": 3, "verse": 9, "summary": "Give therefore thy servant an understanding heart."}, {"reference": "Proverbs 1:7", "book_number": 20, "chapter": 1, "verse": 7, "summary": "The fear of the LORD is the beginning of knowledge."}], ["Asked God for wisdom at Gibeon", "Built and dedicated the Temple", "Hosted the Queen of Sheba"], ["God-given wisdom and administrative excellence"], ["Allowed foreign alliances and idols to turn his heart in old age"], ["Starting well with wisdom requires finishing well in wholehearted devotion."]),
    ("joshua", "Joshua", "Courageous obedience", "Moses' faithful assistant who spied out Canaan, succeeded Moses, and led Israel across the Jordan River into the Promised Land.", "Lived c. 15th–14th century BC during the Exodus and conquest of Canaan.", [{"reference": "Joshua 1:9", "book_number": 6, "chapter": 1, "verse": 9, "summary": "Be strong and of a good courage."}, {"reference": "Joshua 24:15", "book_number": 6, "chapter": 24, "verse": 15, "summary": "As for me and my house, we will serve the LORD."}], ["Brought back a faithful spy report", "Crossed the Jordan River on dry ground", "Led Israel around Jericho", "Renewed the covenant at Shechem"], ["Steadfast faith and military obedience"], ["Acted hastily in the Gibeonite treaty without inquiring of the Lord"], ["Always seek God's counsel before making major commitments."]),
    ("mary", "Mary (Mother of Jesus)", "Humble surrender and praise", "A young woman of Nazareth chosen by God to bear Jesus, treasuring God's promises from Bethlehem to the cross and Pentecost.", "Lived c. 20 BC–AD 50 in Nazareth, Bethlehem, and Jerusalem.", [{"reference": "Luke 1:38", "book_number": 42, "chapter": 1, "verse": 38, "summary": "Be it unto me according to thy word."}, {"reference": "Luke 1:46-47", "book_number": 42, "chapter": 1, "verse": 46, "summary": "My soul doth magnify the Lord."}], ["Visited by Gabriel", "Sang the Magnificat", "Gave birth to Jesus in Bethlehem", "Stood faithfully by the cross"], ["Humble obedience and scripture-soaked praise"], ["Experienced deep sorrow as Simeon prophesied"], ["Surrendering to God's word brings eternal blessing even through uncertainty."]),
    ("sarah", "Sarah", "Trusting God's timing", "Wife of Abraham who waited decades for God's promised son Isaac and learned that nothing is too hard for the Lord.", "Lived c. 2081–1954 BC alongside Abraham in Canaan.", [{"reference": "Genesis 18:14", "book_number": 1, "chapter": 18, "verse": 14, "summary": "Is any thing too hard for the LORD?"}, {"reference": "Hebrews 11:11", "book_number": 58, "chapter": 11, "verse": 11, "summary": "Through faith also Sara herself received strength."}], ["Journeyed from Ur to Canaan", "Gave birth to Isaac in her old age"], ["Loyal partnership with Abraham", "Faith that God keeps His word"], ["Impatience with Hagar and initial laughter at God's promise"], ["God's delays are not denials; His promises arrive right on time."]),
]

EXTRA_TIMELINES = [
    (11, "Patriarchs", "c. 1898 BC", "Joseph in Egypt", "Joseph rises from prison to governor of Egypt and preserves his family.", "Genesis 41:39-41", 1, 41),
    (12, "Judges", "c. 1150 BC", "Ruth & Boaz in Bethlehem", "A Moabite widow is redeemed into the lineage of King David and Jesus.", "Ruth 4:13-17", 8, 4),
    (13, "Kingdom", "c. 960 BC", "Solomon Builds the Temple", "Solomon constructs and dedicates the House of the Lord in Jerusalem.", "1 Kings 8:22-30", 11, 8),
    (14, "Divided Kingdom", "c. 850 BC", "Elijah on Mount Carmel", "The Lord answers by fire and proves He alone is God.", "1 Kings 18:36-39", 11, 18),
    (15, "Exile & Return", "c. 586–538 BC", "Daniel in Babylon", "Faithful exiles honor God in Babylon before Cyrus decrees Israel's return.", "Daniel 6:26-27", 27, 6),
    (16, "Exile & Return", "c. 445 BC", "Nehemiah Rebuilds Jerusalem's Wall", "Nehemiah leads the people in rebuilding Jerusalem in 52 days.", "Nehemiah 6:15-16", 16, 6),
]

EXTRA_GEO = [
    ("ur", "Ur of the Chaldees", "Mesopotamia", 30.9628, 46.1031, "Birthplace of Abraham where God first called him to step out in faith.", ["Abraham's early life", "Call to leave Mesopotamia"], "Genesis 11:31", 1, 11),
    ("goshen", "Egypt / Goshen", "Nile Delta", 30.7865, 31.8320, "Region where Joseph settled Israel's family and where Moses later confronted Pharaoh.", ["Joseph rules Egypt", "Israel multiplies in Goshen", "Ten Plagues"], "Genesis 47:27", 1, 47),
    ("jericho", "Jericho", "Jordan Valley", 31.8711, 35.4444, "First city conquered by Joshua; later where Jesus healed blind Bartimaeus and met Zacchaeus.", ["Walls fall before Israel", "Zacchaeus climbs the sycamore tree"], "Joshua 6:20", 6, 6),
    ("carmel", "Mount Carmel", "Northern Israel", 32.7333, 35.0333, "Mountain overlooking the Mediterranean where Elijah confronted the prophets of Baal.", ["Elijah's altar & fire from heaven"], "1 Kings 18:38", 11, 18),
    ("ephesus", "Ephesus", "Asia Minor (Turkey)", 37.9411, 27.3419, "Major center of Paul's third missionary journey and recipient of the Epistle to the Ephesians.", ["Paul teaches 2+ years", "Letter to the Ephesians"], "Acts 19:10", 44, 19),
    ("patmos", "Island of Patmos", "Aegean Sea", 37.3167, 26.5500, "Island where the Apostle John was exiled and received the Book of Revelation.", ["John's vision of the risen Christ"], "Revelation 1:9", 66, 1),
]

RICHER_FAMILY_LESSONS = [
    (
        "Daniel & the Lions' Den",
        "Ages 6-12",
        "Daniel 6:10-22",
        "Even when a new law forbade praying to anyone except the king, Daniel opened his windows toward Jerusalem and prayed three times a day as usual. God sent His angel to shut the lions' mouths and kept Daniel completely safe!",
        "1) Read Daniel 6:16-22 aloud together. 2) Ask each family member to name one time they needed courage. 3) Pray together for boldness at school and work.",
        "How many times a day did Daniel pray even when it was against the law?",
        "Three times a day",
    ),
    (
        "Jesus Calms the Storm",
        "Ages 4-10",
        "Mark 4:35-41",
        "While Jesus and His disciples sailed across the Sea of Galilee, a fierce storm rocked the boat. Jesus woke up, spoke 'Peace, be still!', and the wind and waves immediately became calm.",
        "1) Make storm sound effects together, then freeze when someone says 'Peace, be still!'. 2) Talk about what to do when we feel afraid.",
        "What three words did Jesus say to calm the wind and the sea?",
        "Peace, be still",
    ),
]


def main():
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            # 1. Support fractional points (1, 1.5, 2, 5)
            cur.execute("ALTER TABLE users ALTER COLUMN points TYPE DOUBLE PRECISION USING points::DOUBLE PRECISION;")
            cur.execute("ALTER TABLE quiz_attempts ALTER COLUMN points_earned TYPE DOUBLE PRECISION USING points_earned::DOUBLE PRECISION;")

            # 2. Extra Characters
            char_rows = [
                (s, n, exp, bio, hist, json.dumps(p), json.dumps(ev), json.dumps(st), json.dumps(wk), json.dumps(ls))
                for s, n, exp, bio, hist, p, ev, st, wk, ls in EXTRA_CHARACTERS
            ]
            execute_values(
                cur,
                """
                INSERT INTO bible_characters (slug, name, learning_experience, biography, historical_background, relevant_passages, major_events, strengths, weaknesses, modern_lessons)
                VALUES %s
                ON CONFLICT (slug) DO UPDATE SET
                    name = EXCLUDED.name, learning_experience = EXCLUDED.learning_experience,
                    biography = EXCLUDED.biography, historical_background = EXCLUDED.historical_background,
                    relevant_passages = EXCLUDED.relevant_passages, major_events = EXCLUDED.major_events,
                    strengths = EXCLUDED.strengths, weaknesses = EXCLUDED.weaknesses, modern_lessons = EXCLUDED.modern_lessons
                """,
                char_rows,
            )

            # 3. Extra Timelines
            execute_values(
                cur,
                """
                INSERT INTO bible_timeline_events (order_index, era, approx_date, title, description, reference, book_number, chapter)
                VALUES %s
                ON CONFLICT (order_index) DO UPDATE SET
                    era = EXCLUDED.era, approx_date = EXCLUDED.approx_date, title = EXCLUDED.title,
                    description = EXCLUDED.description, reference = EXCLUDED.reference,
                    book_number = EXCLUDED.book_number, chapter = EXCLUDED.chapter
                """,
                EXTRA_TIMELINES,
            )

            # 4. Extra Geography
            geo_rows = [
                (s, n, r, lat, lon, sig, json.dumps(ev), ref, bn, ch)
                for s, n, r, lat, lon, sig, ev, ref, bn, ch in EXTRA_GEO
            ]
            execute_values(
                cur,
                """
                INSERT INTO bible_geography_locations (slug, name, region, latitude, longitude, significance, key_events, reference, book_number, chapter)
                VALUES %s
                ON CONFLICT (slug) DO UPDATE SET
                    name = EXCLUDED.name, region = EXCLUDED.region,
                    latitude = EXCLUDED.latitude, longitude = EXCLUDED.longitude,
                    significance = EXCLUDED.significance, key_events = EXCLUDED.key_events,
                    reference = EXCLUDED.reference, book_number = EXCLUDED.book_number, chapter = EXCLUDED.chapter
                """,
                geo_rows,
            )

            # 5. Extra Family Lessons
            for title, age, ref, story, act, q, a in RICHER_FAMILY_LESSONS:
                cur.execute("SELECT 1 FROM family_lessons WHERE title = %s", (title,))
                if not cur.fetchone():
                    cur.execute(
                        """
                        INSERT INTO family_lessons (title, age_group, scripture_reference, story_summary, family_activity, quiz_question, quiz_answer)
                        VALUES (%s, %s, %s, %s, %s, %s, %s)
                        """,
                        (title, age, ref, story, act, q, a),
                    )

            print("Expanded Characters (14), Timelines (16), Geography (14), Family Mode, and fractional scoring!")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
