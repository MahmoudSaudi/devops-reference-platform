"""
URL Shortener - Redirect Service

Endpoints:
    GET /health           -> health check
    GET /<short_code>     -> 302 redirect to the original URL, increment clicks

Why a *separate* service?
- Redirect traffic is usually 100x-1000x higher than API traffic.
- Splitting lets us scale redirect independently (HPA in Week 3).
- The redirect service has no write logic beyond `clicks += 1`, so it
  can be cached / replicated more aggressively.
"""
import os

from flask import Flask, redirect, jsonify
from psycopg2 import connect

app = Flask(__name__)

DB_CONFIG = {
    "host":     os.environ.get("DB_HOST", "localhost"),
    "port":     os.environ.get("DB_PORT", "5432"),
    "dbname":   os.environ.get("DB_NAME", "shortener"),
    "user":     os.environ.get("DB_USER", "postgres"),
    "password": os.environ.get("DB_PASSWORD", "postgres"),
}


def get_db():
    return connect(**DB_CONFIG)


@app.get("/health")
def health():
    return jsonify(status="ok", service="redirect")


@app.get("/<short_code>")
def redirect_url(short_code: str):
    """Look up the code, atomically bump the counter, 302 to original.
    302 (not 301) so browsers don't cache - we keep click-counting accurate."""
    conn = get_db()
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                UPDATE urls
                   SET clicks = clicks + 1
                 WHERE short_code = %s
             RETURNING original_url
                """,
                (short_code,),
            )
            row = cur.fetchone()
        conn.commit()
    finally:
        conn.close()

    if not row:
        return jsonify(error="short_code not found"), 404

    return redirect(row[0], code=302)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True)
