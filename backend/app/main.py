from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.db import close_pool, get_cursor, init_pool
from app.routers import academy, ai, bible, community, user_features


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_pool()
    yield
    close_pool()


app = FastAPI(
    title="Verityra Bible API",
    description="Backend API for Verityra Bible — Read. Discover. Understand. Grow.",
    version="1.0.0",
    root_path="/bible",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(bible.router)
app.include_router(ai.router)
app.include_router(user_features.router)
app.include_router(academy.router)
app.include_router(community.router)


@app.get("/health")
def health_check():
    with get_cursor() as cur:
        cur.execute("SELECT COUNT(*) AS version_count FROM bible_versions")
        versions = cur.fetchone()["version_count"]
        cur.execute("SELECT COUNT(*) AS verse_count FROM bible_verses")
        verses = cur.fetchone()["verse_count"]
    return {
        "status": "ok",
        "app": "Verityra Bible",
        "database": "bible_db",
        "versions_loaded": versions,
        "verses_loaded": verses,
    }
