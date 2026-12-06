# syntax=docker/dockerfile:1

# ---- Builder stage ----
# Install deps into /install so we can copy just the packages into the
# final image. Keeps the final image small and layer count low.
FROM python:3.11-slim AS builder

WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- Final stage ----
# Slim runtime. No build tools, no pip cache -> smaller attack surface.
FROM python:3.11-slim

WORKDIR /app

# Installed packages from builder
COPY --from=builder /install /usr/local

# Application code (copy last so code changes don't bust the deps layer)
COPY . .

ENV PYTHONUNBUFFERED=1
ENV PYTHONDONTWRITEBYTECODE=1

EXPOSE 5000

# Healthcheck used by Docker Compose and Kubernetes (Week 3).
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request as u; u.urlopen('http://localhost:5000/health')" || exit 1

# 2 workers is enough for the API (light load). Redirect service uses 4.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", \
     "--access-logfile", "-", "--error-logfile", "-", "app:app"]
