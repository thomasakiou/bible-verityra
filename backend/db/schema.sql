-- Verityra Bible PostgreSQL Schema
-- Database: bible_db

CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- 1. Bible Versions
CREATE TABLE IF NOT EXISTS bible_versions (
    id SERIAL PRIMARY KEY,
    code VARCHAR(32) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    language_code VARCHAR(16) NOT NULL,
    language_name VARCHAR(64) NOT NULL,
    copyright TEXT,
    has_strongs BOOLEAN NOT NULL DEFAULT FALSE,
    testament_scope VARCHAR(16) NOT NULL DEFAULT 'FULL', -- 'FULL' or 'NT'
    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Canonical Bible Books (1..66)
CREATE TABLE IF NOT EXISTS bible_books (
    book_number SMALLINT PRIMARY KEY,
    canonical_name VARCHAR(64) NOT NULL,
    abbreviation VARCHAR(16) NOT NULL,
    testament VARCHAR(4) NOT NULL CHECK (testament IN ('OT', 'NT')),
    book_group VARCHAR(32) NOT NULL,
    chapter_count SMALLINT NOT NULL
);

-- 3. Localized Book Names per Version
CREATE TABLE IF NOT EXISTS bible_book_names (
    version_id INTEGER NOT NULL REFERENCES bible_versions(id) ON DELETE CASCADE,
    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number) ON DELETE CASCADE,
    localized_name VARCHAR(128) NOT NULL,
    chapter_count SMALLINT NOT NULL DEFAULT 0,
    PRIMARY KEY (version_id, book_number)
);

-- 4. Bible Verses
CREATE TABLE IF NOT EXISTS bible_verses (
    id BIGSERIAL PRIMARY KEY,
    version_id INTEGER NOT NULL REFERENCES bible_versions(id) ON DELETE CASCADE,
    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number) ON DELETE CASCADE,
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    text TEXT NOT NULL,
    clean_text TEXT NOT NULL,
    search_vector tsvector GENERATED ALWAYS AS (to_tsvector('simple', clean_text)) STORED,
    UNIQUE (version_id, book_number, chapter, verse)
);

CREATE INDEX IF NOT EXISTS idx_verses_lookup
    ON bible_verses (version_id, book_number, chapter, verse);

CREATE INDEX IF NOT EXISTS idx_verses_compare
    ON bible_verses (book_number, chapter, verse);

CREATE INDEX IF NOT EXISTS idx_verses_search_fts
    ON bible_verses USING GIN (search_vector);

CREATE INDEX IF NOT EXISTS idx_verses_clean_trgm
    ON bible_verses USING GIN (clean_text gin_trgm_ops);

-- 5. Users
CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    display_name VARCHAR(120) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    preferred_version_code VARCHAR(32) DEFAULT 'kjvpce',
    streak_days INTEGER NOT NULL DEFAULT 1,
    last_active_date DATE,
    points DOUBLE PRECISION NOT NULL DEFAULT 0,
    verses_learned INTEGER NOT NULL DEFAULT 0,
    church_name VARCHAR(160),
    is_premium BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. User Bookmarks & Highlights
CREATE TABLE IF NOT EXISTS user_bookmarks (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    version_code VARCHAR(32) NOT NULL,
    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    highlight_color VARCHAR(24), -- e.g., 'gold', 'blue', 'green', 'pink', or NULL for bookmark only
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, book_number, chapter, verse)
);

-- 7. User Notes
CREATE TABLE IF NOT EXISTS user_notes (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    version_code VARCHAR(32) NOT NULL,
    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    title VARCHAR(200),
    content TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Daily Verses & Devotionals
CREATE TABLE IF NOT EXISTS daily_verses (
    id SERIAL PRIMARY KEY,
    day_of_year SMALLINT UNIQUE NOT NULL,
    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    theme VARCHAR(120) NOT NULL,
    devotional TEXT NOT NULL DEFAULT '',
    reflection TEXT NOT NULL,
    prayer_point TEXT NOT NULL,
    daily_confession TEXT NOT NULL DEFAULT '',
    practical_action TEXT NOT NULL DEFAULT ''
);

-- 9. Reading Plans
CREATE TABLE IF NOT EXISTS reading_plans (
    id SERIAL PRIMARY KEY,
    slug VARCHAR(64) UNIQUE NOT NULL,
    title VARCHAR(160) NOT NULL,
    description TEXT NOT NULL,
    duration_days INTEGER NOT NULL,
    category VARCHAR(64) NOT NULL,
    is_premium BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE IF NOT EXISTS reading_plan_days (
    id SERIAL PRIMARY KEY,
    plan_id INTEGER NOT NULL REFERENCES reading_plans(id) ON DELETE CASCADE,
    day_number INTEGER NOT NULL,
    title VARCHAR(160) NOT NULL,
    book_number SMALLINT NOT NULL REFERENCES bible_books(book_number),
    start_chapter SMALLINT NOT NULL,
    end_chapter SMALLINT NOT NULL,
    devotional_note TEXT,
    UNIQUE (plan_id, day_number)
);

CREATE TABLE IF NOT EXISTS user_reading_progress (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    plan_id INTEGER NOT NULL REFERENCES reading_plans(id) ON DELETE CASCADE,
    completed_days INTEGER[] NOT NULL DEFAULT '{}',
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, plan_id)
);

-- 10. Bible Quiz Questions & Attempts
CREATE TABLE IF NOT EXISTS quiz_questions (
    id SERIAL PRIMARY KEY,
    category VARCHAR(64) NOT NULL, -- 'OT', 'NT', 'Characters', 'Verses', 'General'
    difficulty VARCHAR(16) NOT NULL DEFAULT 'medium',
    question TEXT NOT NULL,
    options JSONB NOT NULL, -- ["A", "B", "C", "D"]
    correct_index SMALLINT NOT NULL,
    reference VARCHAR(80) NOT NULL,
    explanation TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS quiz_attempts (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category VARCHAR(64) NOT NULL,
    score INTEGER NOT NULL,
    total_questions INTEGER NOT NULL,
    points_earned DOUBLE PRECISION NOT NULL,
    is_timed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS user_seen_questions (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    question_id INTEGER NOT NULL REFERENCES quiz_questions(id) ON DELETE CASCADE,
    seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, question_id)
);

-- 10b. User Badges
CREATE TABLE IF NOT EXISTS user_badges (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    badge_code VARCHAR(64) NOT NULL,
    badge_name VARCHAR(120) NOT NULL,
    badge_description TEXT NOT NULL,
    earned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, badge_code)
);

-- 10c. Multiplayer Competitions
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

-- 11. Prayer Journey Tracker
CREATE TABLE IF NOT EXISTS prayer_requests (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(200) NOT NULL,
    details TEXT,
    status VARCHAR(24) NOT NULL DEFAULT 'ongoing' CHECK (status IN ('ongoing', 'answered', 'awaiting')),
    testimony TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 12. Spiritual Journal
CREATE TABLE IF NOT EXISTS spiritual_journal_entries (
    id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    entry_type VARCHAR(32) NOT NULL CHECK (entry_type IN ('personal_prayer', 'testimony', 'lesson', 'reflection', 'prayer_request')),
    title VARCHAR(200) NOT NULL,
    content TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 13. Bible Character Discovery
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

-- 14. Interactive Bible Timeline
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

-- 15. Christian Community & Fellowship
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

-- 16. Bible Geography Explorer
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

-- 17. Family Bible Mode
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
