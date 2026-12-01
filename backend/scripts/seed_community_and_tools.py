import json
import os
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

GEO_LOCATIONS = [
    ("jerusalem", "Jerusalem", "Judea", 31.7683, 35.2137, "The City of David, site of Solomon's Temple, Jesus' crucifixion and resurrection, and Pentecost.", ["David captures Zion", "Solomon builds the Temple", "Jesus' crucifixion & resurrection", "Day of Pentecost"], "Psalm 122:1-3", 19, 122),
    ("bethlehem", "Bethlehem", "Judea", 31.7054, 35.2024, "Birthplace of King David and Jesus Christ, fulfilling Micah's prophecy.", ["Ruth & Boaz", "David anointed by Samuel", "Birth of Jesus"], "Luke 2:4-11", 42, 2),
    ("nazareth", "Nazareth", "Galilee", 32.6996, 35.3035, "Hometown where Jesus grew up in wisdom and stature.", ["Annunciation to Mary", "Jesus' boyhood", "Reading Isaiah in the synagogue"], "Luke 4:16-21", 42, 4),
    ("galilee", "Sea of Galilee", "Galilee", 32.8231, 35.5831, "Center of Jesus' healing, teaching, and miracles with the fishermen disciples.", ["Calling Peter, Andrew, James, John", "Calming the storm", "Feeding the 5,000"], "Mark 4:39", 41, 4),
    ("sinai", "Mount Sinai", "Sinai Peninsula", 28.5392, 33.9750, "Where God gave Moses the Ten Commandments and established the covenant with Israel.", ["Burning bush nearby", "Ten Commandments given", "Elijah's refuge"], "Exodus 19:20", 2, 19),
    ("damascus", "Damascus", "Syria", 33.5138, 36.2765, "Ancient city where Saul of Tarsus encountered the risen Christ and was baptized.", ["Saul's conversion on Damascus road", "Ananias prays for Saul"], "Acts 9:3-18", 44, 9),
    ("babylon", "Babylon", "Mesopotamia", 32.5364, 44.4208, "Capital of the Babylonian Empire where Daniel, Shadrach, Meshach, and Abednego served faithfully during exile.", ["Fiery furnace", "Daniel in the lions' den"], "Daniel 6:10-22", 27, 6),
    ("rome", "Rome", "Italy", 41.9028, 12.4964, "Heart of the Roman Empire where Paul preached under house arrest and wrote Prison Epistles.", ["Paul's Epistle to the Romans", "Paul's final ministry in Rome"], "Acts 28:30-31", 44, 28),
]

FAMILY_LESSONS = [
    ("David & Goliath: Courage in God", "Ages 6-10", "1 Samuel 17:45", "Young David trusted God instead of his own size and defeated the giant Goliath with a sling and a stone.", "Act out the story together and write down one 'giant' worry you are trusting God with this week.", "What did David say he came in when facing Goliath?", "In the name of the LORD of hosts!"),
    ("Noah's Ark & God's Promise", "Ages 4-8", "Genesis 9:13", "God kept Noah, his family, and the animals safe in the ark and placed a rainbow in the sky as a promise.", "Draw a rainbow together and name 3 things you are thankful God keeps safe.", "What sign did God place in the sky after the flood?", "A rainbow."),
    ("The Good Samaritan", "Ages 7-12", "Luke 10:33-37", "Jesus told a story about a traveler who stopped to care for someone in need, showing us who our neighbor is.", "Choose one kind act to do together for a neighbor, classmate, or family member this week.", "Who showed mercy to the injured traveler?", "The Good Samaritan."),
]


def main():
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD or None
    )
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS community_groups (
                    id SERIAL PRIMARY KEY,
                    name VARCHAR(160) NOT NULL,
                    group_type VARCHAR(32) NOT NULL CHECK (group_type IN ('study_group', 'church_group')),
                    description TEXT NOT NULL,
                    created_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                CREATE TABLE IF NOT EXISTS community_group_members (
                    group_id INTEGER NOT NULL REFERENCES community_groups(id) ON DELETE CASCADE,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    role VARCHAR(24) NOT NULL DEFAULT 'member',
                    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
                    PRIMARY KEY (group_id, user_id)
                );
                CREATE TABLE IF NOT EXISTS community_posts (
                    id SERIAL PRIMARY KEY,
                    group_id INTEGER REFERENCES community_groups(id) ON DELETE CASCADE,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    post_type VARCHAR(32) NOT NULL CHECK (post_type IN ('reflection', 'discussion', 'testimony', 'prayer_request')),
                    scripture_reference VARCHAR(80),
                    title VARCHAR(200) NOT NULL,
                    content TEXT NOT NULL,
                    report_count INTEGER NOT NULL DEFAULT 0,
                    is_hidden BOOLEAN NOT NULL DEFAULT FALSE,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                CREATE TABLE IF NOT EXISTS community_comments (
                    id SERIAL PRIMARY KEY,
                    post_id INTEGER NOT NULL REFERENCES community_posts(id) ON DELETE CASCADE,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    content TEXT NOT NULL,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                CREATE TABLE IF NOT EXISTS community_study_sessions (
                    id SERIAL PRIMARY KEY,
                    group_id INTEGER REFERENCES community_groups(id) ON DELETE CASCADE,
                    host_user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    title VARCHAR(200) NOT NULL,
                    scripture_reference VARCHAR(80),
                    scheduled_at VARCHAR(80) NOT NULL,
                    meeting_link VARCHAR(255),
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                CREATE TABLE IF NOT EXISTS community_reports (
                    id SERIAL PRIMARY KEY,
                    post_id INTEGER NOT NULL REFERENCES community_posts(id) ON DELETE CASCADE,
                    reporter_user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    reason VARCHAR(64) NOT NULL,
                    details TEXT,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
                    UNIQUE (post_id, reporter_user_id)
                );
                CREATE TABLE IF NOT EXISTS bible_geography_locations (
                    id SERIAL PRIMARY KEY,
                    slug VARCHAR(64) UNIQUE NOT NULL,
                    name VARCHAR(120) NOT NULL,
                    region VARCHAR(120) NOT NULL,
                    latitude DOUBLE PRECISION NOT NULL,
                    longitude DOUBLE PRECISION NOT NULL,
                    significance TEXT NOT NULL,
                    key_events JSONB NOT NULL,
                    reference VARCHAR(80) NOT NULL,
                    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number),
                    chapter SMALLINT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS family_lessons (
                    id SERIAL PRIMARY KEY,
                    created_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
                    title VARCHAR(200) NOT NULL,
                    age_group VARCHAR(32) NOT NULL DEFAULT 'Ages 6-10',
                    scripture_reference VARCHAR(80) NOT NULL,
                    story_summary TEXT NOT NULL,
                    family_activity TEXT NOT NULL,
                    quiz_question TEXT NOT NULL,
                    quiz_answer TEXT NOT NULL,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                """
            )

            geo_rows = [
                (s, n, r, lat, lon, sig, json.dumps(ev), ref, bn, ch)
                for s, n, r, lat, lon, sig, ev, ref, bn, ch in GEO_LOCATIONS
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

            cur.execute("SELECT COUNT(*) FROM family_lessons")
            if cur.fetchone()[0] == 0:
                execute_values(
                    cur,
                    """
                    INSERT INTO family_lessons (title, age_group, scripture_reference, story_summary, family_activity, quiz_question, quiz_answer)
                    VALUES %s
                    """,
                    FAMILY_LESSONS,
                )

            cur.execute("SELECT COUNT(*) FROM community_groups")
            if cur.fetchone()[0] == 0:
                execute_values(
                    cur,
                    "INSERT INTO community_groups (name, group_type, description) VALUES %s",
                    [
                        ("Gospel & Grace Study Group", "study_group", "Weekly inductive study through the Gospels and Epistles."),
                        ("Global Believers Fellowship", "church_group", "A welcoming church fellowship sharing prayers, testimonies, and encouragement."),
                    ],
                )

            print("Community, Geography & Family Bible Mode tables seeded!")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
