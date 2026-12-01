import json
import os
import psycopg2
from psycopg2.extras import execute_values

DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "bible_db")
DB_USER = os.getenv("DB_USER", "postgres")
DB_PASSWORD = os.getenv("DB_PASSWORD", "")

NEW_QUESTIONS = [
    # WhoSaidIt — Identify who said a particular statement
    ("WhoSaidIt", "easy", "Who said: 'Am I my brother's keeper?'", ["Abel", "Cain", "Seth", "Lamech"], 1, "Genesis 4:9", "Cain replied to God with these words after killing his brother Abel."),
    ("WhoSaidIt", "easy", "Who said: 'Speak, LORD; for thy servant heareth.'", ["Samuel", "Eli", "David", "Nathan"], 0, "1 Samuel 3:9", "Young Samuel answered the Lord's call in the tabernacle at Shiloh."),
    ("WhoSaidIt", "medium", "Who said: 'Here am I; send me.'", ["Jeremiah", "Ezekiel", "Isaiah", "Daniel"], 2, "Isaiah 6:8", "Isaiah responded to God's call after seeing the Lord high and lifted up in the temple."),
    ("WhoSaidIt", "medium", "Who said: 'As for me and my house, we will serve the LORD.'", ["Moses", "Caleb", "Joshua", "Gideon"], 2, "Joshua 24:15", "Joshua challenged Israel at Shechem to choose whom they would serve."),
    ("WhoSaidIt", "easy", "Who said: 'Thou art the Christ, the Son of the living God.'", ["John", "Andrew", "Peter", "Thomas"], 2, "Matthew 16:16", "Simon Peter made this confession at Caesarea Philippi."),
    ("WhoSaidIt", "medium", "Who said: 'Whither thou goest, I will go; and where thou lodgest, I will lodge.'", ["Naomi", "Ruth", "Esther", "Hannah"], 1, "Ruth 1:16", "Ruth spoke these words of loyalty to her mother-in-law Naomi."),
    ("WhoSaidIt", "hard", "Who said: 'Almost thou persuadest me to be a Christian.'", ["Felix", "Festus", "King Agrippa", "Cornelius"], 2, "Acts 26:28", "King Agrippa responded to the Apostle Paul's defense in Caesarea."),

    # GuessBook — Guess the Bible book from a passage
    ("GuessBook", "easy", "Guess the book: 'In the beginning was the Word, and the Word was with God, and the Word was God.'", ["Genesis", "Matthew", "John", "Revelation"], 2, "John 1:1", "The Gospel of John opens by declaring the eternal divinity of Christ, the Word."),
    ("GuessBook", "easy", "Guess the book: 'The LORD is my shepherd; I shall not want. He maketh me to lie down in green pastures.'", ["Proverbs", "Psalms", "Isaiah", "Ecclesiastes"], 1, "Psalm 23:1-2", "Psalm 23 is David's beloved shepherd psalm."),
    ("GuessBook", "medium", "Guess the book: 'To every thing there is a season, and a time to every purpose under the heaven.'", ["Proverbs", "Job", "Ecclesiastes", "Song of Solomon"], 2, "Ecclesiastes 3:1", "Ecclesiastes reflects on time, seasons, and purpose under the sun."),
    ("GuessBook", "medium", "Guess the book: 'For by grace are ye saved through faith; and that not of yourselves: it is the gift of God.'", ["Romans", "Galatians", "Ephesians", "Philippians"], 2, "Ephesians 2:8", "Paul's letter to the Ephesians emphasizes salvation by grace through faith."),
    ("GuessBook", "medium", "Guess the book: 'Now faith is the substance of things hoped for, the evidence of things not seen.'", ["Hebrews", "James", "1 Peter", "Romans"], 0, "Hebrews 11:1", "Hebrews 11 is the great 'Hall of Faith' chapter."),
    ("GuessBook", "hard", "Guess the book: 'But let judgment run down as waters, and righteousness as a mighty stream.'", ["Micah", "Amos", "Hosea", "Joel"], 1, "Amos 5:24", "The prophet Amos called Israel to genuine justice and righteousness."),
]


def main():
    conn = psycopg2.connect(
        host=DB_HOST,
        port=DB_PORT,
        dbname=DB_NAME,
        user=DB_USER,
        password=DB_PASSWORD or None,
    )
    conn.autocommit = True
    try:
        with conn.cursor() as cur:
            # Apply schema additions safely on existing tables
            cur.execute("ALTER TABLE users ADD COLUMN IF NOT EXISTS church_name VARCHAR(160);")
            cur.execute("ALTER TABLE quiz_attempts ADD COLUMN IF NOT EXISTS is_timed BOOLEAN NOT NULL DEFAULT FALSE;")
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS user_badges (
                    id SERIAL PRIMARY KEY,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    badge_code VARCHAR(64) NOT NULL,
                    badge_name VARCHAR(120) NOT NULL,
                    badge_description TEXT NOT NULL,
                    earned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
                    UNIQUE (user_id, badge_code)
                );
                """
            )
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS multiplayer_matches (
                    id SERIAL PRIMARY KEY,
                    match_code VARCHAR(12) UNIQUE NOT NULL,
                    host_user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    guest_user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
                    category VARCHAR(64) NOT NULL DEFAULT 'All',
                    question_ids JSONB NOT NULL,
                    host_score INTEGER,
                    guest_score INTEGER,
                    status VARCHAR(24) NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'active', 'completed')),
                    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                """
            )

            # Insert new questions idempotently by checking question text
            inserted = 0
            for cat, diff, q, opts, ci, ref, exp in NEW_QUESTIONS:
                cur.execute("SELECT 1 FROM quiz_questions WHERE question = %s", (q,))
                if not cur.fetchone():
                    cur.execute(
                        """
                        INSERT INTO quiz_questions (category, difficulty, question, options, correct_index, reference, explanation)
                        VALUES (%s, %s, %s, %s, %s, %s, %s)
                        """,
                        (cat, diff, q, json.dumps(opts), ci, ref, exp),
                    )
                    inserted += 1
            print(f"Quiz Arena migration complete. Inserted {inserted} new questions.")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
