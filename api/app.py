"""
URL Shortener - API Service

Endpoints:
    GET  /health                -> health check
    POST /api/shorten           -> create a short URL  (body: {"url": "https://..."})
    GET  /api/stats/<code>      -> return stats for a short code

This service only writes to / reads from the `urls` table.
The redirect service handles the actual 302 redirects (separation of concerns).
"""

import os
import string
import random

from flask import Flask, request, jsonify
from psycopg2 import connect, IntegrityError
from psycopg2.extras import RealDictCursor

app = Flask(__name__)

# Read DB config from env so the same image works in dev, staging, prod.
DB_CONFIG = {
    "host": os.environ.get("DB_HOST", "localhost"),
    "port": os.environ.get("DB_PORT", "5432"),
    "dbname": os.environ.get("DB_NAME", "shortener"),
    "user": os.environ.get("DB_USER", "postgres"),
    "password": os.environ.get("DB_PASSWORD", "postgres"),
}

SHORT_CODE_LENGTH = 6
ALPHABET = string.ascii_letters + string.digits  # 62 chars -> 62^6 ~ 56B combos


def get_db():
    """Open a new connection. Flask is stateless across requests,
    so we open/close per request (simple + safe). For high-throughput
    production you'd use a connection pool (e.g. psycopg-pool)."""
    return connect(**DB_CONFIG)


def init_db():
    """Create the urls table if missing. Idempotent.
    Called once on module import so the service self-bootstraps."""
    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS urls (
                    id            SERIAL PRIMARY KEY,
                    original_url  TEXT        NOT NULL,
                    short_code    VARCHAR(10) UNIQUE NOT NULL,
                    clicks        INTEGER     DEFAULT 0,
                    created_at    TIMESTAMP   DEFAULT CURRENT_TIMESTAMP
                );
                CREATE INDEX IF NOT EXISTS idx_urls_short_code
                    ON urls (short_code);
            """
            )
        conn.commit()
    finally:
        conn.close()


def generate_short_code(length: int = SHORT_CODE_LENGTH) -> str:
    """Random short code. Collisions are astronomically unlikely
    (62^6 ~ 56 billion), but we still retry on insert below."""
    return "".join(random.choices(ALPHABET, k=length))


# ------------------------------------------------------------------ routes


@app.get("/health")
def health():
    """Liveness/readiness probe target (K8s will use this in Week 3)."""
    return jsonify(status="ok", service="api")


@app.post("/api/shorten")
def shorten_url():
    data = request.get_json(silent=True) or {}
    original_url = data.get("url")
    if not original_url:
        return jsonify(error='field "url" is required'), 400

    conn = get_db()
    try:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            short_code = generate_short_code()
            try:
                cur.execute(
                    """
                    INSERT INTO urls (original_url, short_code)
                    VALUES (%s, %s)
                    RETURNING id, short_code, original_url, clicks, created_at
                    """,
                    (original_url, short_code),
                )
                row = cur.fetchone()
            except IntegrityError:
                # Collision on unique constraint - retry once with a new code.
                conn.rollback()
                short_code = generate_short_code()
                cur.execute(
                    """
                    INSERT INTO urls (original_url, short_code)
                    VALUES (%s, %s)
                    RETURNING id, short_code, original_url, clicks, created_at
                    """,
                    (original_url, short_code),
                )
                row = cur.fetchone()
        conn.commit()
        return jsonify(dict(row)), 201
    finally:
        conn.close()


@app.get("/api/stats/<short_code>")
def get_stats(short_code: str):
    conn = get_db()
    try:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute(
                """
                SELECT id, original_url, short_code, clicks, created_at
                FROM urls
                WHERE short_code = %s
                """,
                (short_code,),
            )
            row = cur.fetchone()
    finally:
        conn.close()

    if not row:
        return jsonify(error="short_code not found"), 404
    return jsonify(dict(row))


# ------------------------------------------------------------------ startup

# Initialise the schema on import. Runs once per gunicorn worker.
# A multi-worker race here is harmless: CREATE TABLE IF NOT EXISTS is idempotent.
try:
    init_db()
except Exception as exc:  # noqa: BLE001
    # DB might not be ready yet on first boot; the first real request
    # will fail loudly and docker `restart: unless-stopped` will retry.
    print(f"[api] DB init failed on startup: {exc}")


if __name__ == "__main__":
    # Local dev only. In Docker we run gunicorn (see Dockerfile).
    app.run(host="0.0.0.0", port=5000, debug=True)
