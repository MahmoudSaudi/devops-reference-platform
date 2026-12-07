# DevOps Reference Platform — URL Shortener

A multi-service URL shortener built to demonstrate a complete DevOps workflow:
containerization → CI/CD → Kubernetes orchestration → operations automation.

> Status: **Week 2 of 5** — containerization + CI pipeline complete. See [Roadmap](#roadmap).

![CI](https://github.com/<your-username>/devops-reference-platform/actions/workflows/ci.yml/badge.svg)

---

## Why this project?

Most "DevOps tutorial" projects stop at `docker-compose up`. This one is
engineered as a **reference platform**: each layer solves a real problem
you'll meet on the job, and every tool choice is documented with a *why*,
not just a *how*.

| Tool          | Where it's used                       | Why this tool, not another                          |
|---------------|---------------------------------------|-----------------------------------------------------|
| Docker        | Packaging each service               | Reproducible envs; small multi-stage images         |
| Nginx         | Edge proxy in front of the services   | Reverse proxy + rate limit + JSON logs + TLS in one |
| GitHub Actions| CI (Week 2)                           | Native to GitHub, no extra infra, free for OSS       |
| Jenkins       | CD (Week 4)                           | Manual approval gates + `Jenkinsfile` as code        |
| Kubernetes    | Orchestration (Week 3)                | Scaling, self-healing, declarative                   |
| Helm          | K8s packaging (Week 3)                | Templating + multi-env values + rollback             |
| Linux admin   | Ops automation (Week 5)               | Backups, log analysis, health checks, systemd timers |

---

## Architecture (Week 1)

```
                       Browser
                         |
                    http://localhost:8080
                         |
            +---------------------------+
            |   nginx (reverse proxy)    |
            |   - static frontend        |
            |   - /api/*   -> api:5000   |
            |   - /<code>  -> redirect   |
            |   - rate limit + JSON logs |
            +-----+-------------+--------+
                  |             |
            +-----v---+   +-----v------+
            |  api    |   |  redirect   |
            | Flask   |   |  Flask      |
            | :5000   |   |  :5000      |
            +----+----+   +------+------+
                 |               |
                 +-------+-------+
                         |
                  +------v------+
                  | PostgreSQL  |
                  |   :5432     |
                  +-------------+
```

| Service  | Image                    | Port (internal) | Role                                     |
|----------|--------------------------|-----------------|------------------------------------------|
| nginx    | `nginx:1.25-alpine`      | 80              | Reverse proxy, rate limit, static site   |
| api      | `python:3.11-slim`+Flask | 5000            | `POST /api/shorten`, `GET /api/stats/*`  |
| redirect | `python:3.11-slim`+Flask | 5000            | `GET /<code>` → 302, bumps click counter |
| db       | `postgres:16-alpine`     | 5432            | Persistent storage for the `urls` table  |

---

## Quick start

Requirements: Docker + Docker Compose v2 + GNU Make.

```bash
git clone <your-repo-url> devops-reference-platform
cd devops-reference-platform

make up        # build + start everything in the background
make smoke     # hit /health through nginx
make logs      # tail all services
make down      # stop
```

Then open **http://localhost:8080** in your browser.

### Manual smoke test

```bash
# 1. Health check (through nginx -> api)
curl http://localhost:8080/health
#   {"service":"api","status":"ok"}

# 2. Shorten a URL
curl -X POST http://localhost:8080/api/shorten \
     -H 'Content-Type: application/json' \
     -d '{"url":"https://example.com/some/long/path"}'
#   {"clicks":0,"created_at":"...","id":1,"original_url":"...","short_code":"aB3xY9"}

# 3. Follow the short code (expect 302)
curl -i http://localhost:8080/aB3xY9

# 4. View stats
curl http://localhost:8080/api/stats/aB3xY9
```

---

## Project structure

```
.
├── api/                      # API service (create + stats)
│   ├── Dockerfile            # multi-stage build (builder -> slim runtime)
│   ├── app.py                # Flask app, ~150 LOC
│   ├── requirements.txt
│   ├── requirements-dev.txt  # pytest
│   └── tests/
│       └── test_app.py
├── redirect/                 # Redirect service (302 + click counter)
│   ├── Dockerfile
│   ├── app.py
│   └── requirements.txt
├── nginx/                    # Reverse proxy + static frontend
│   ├── Dockerfile
│   ├── nginx.conf            # rate limit + JSON logs + routing
│   └── static/
│       └── index.html        # minimal UI (Bootstrap via CDN)
├── docker-compose.yml        # ties it all together
├── .github/workflows/
│   └── ci.yml                # GitHub Actions CI (Week 2)
├── .flake8                   # flake8 config (max-line-length=100)
├── pyproject.toml            # black config
├── Makefile                  # `make up`, `make ci-local`, ...
└── README.md
```

---

## What Week 1 demonstrates

- **Multi-stage Docker builds** — final images are ~120 MB, not ~900 MB.
- **Service separation** — API and redirect scale independently.
- **Nginx as a smart edge** — routing by URL pattern, rate limiting per IP,
  access logs in structured JSON (consumed by Week 5's log analyzer).
- **Health checks everywhere** — every container has a `HEALTHCHECK`, and
  `docker-compose` waits for `db` to be healthy before starting the services
  that depend on it.
- **Idempotent DB bootstrap** — the API creates its own schema on startup;
  no separate migration step needed for dev.

---

## CI Pipeline (Week 2)

All pushes and pull requests to `main` run through a 4-stage pipeline in
GitHub Actions:

```
┌──────────┐     ┌──────────┐     ┌──────────────────┐     ┌──────────────┐
│  lint    │ ──▶ │  test    │ ──▶ │ build + Trivy    │ ──▶ │ push to GHCR │
│ flake8   │     │ pytest   │     │ scan (HIGH/CRIT) │     │ (main only)  │
│ black    │     │          │     │                  │     │              │
│ hadolint │     │          │     │                  │     │              │
└──────────┘     └──────────┘     └──────────────────┘     └──────────────┘
   PR + push        PR + push        PR + push               push only
```

### Jobs

| Job          | Tool                | Fails on                           |
|--------------|---------------------|------------------------------------|
| `lint`       | flake8, black, hadolint | any style violation            |
| `test`       | pytest              | any failing unit test              |
| `build-and-scan` | Docker buildx + Trivy | HIGH/CRITICAL CVEs in images   |
| `push`       | GHCR                | (only on `push` to main)           |

### Image tags on GHCR

After merge to `main`, two tags are pushed per image:
- `ghcr.io/<owner>/<repo>/shortener-api:<commit-sha>` — immutable, for traceability
- `ghcr.io/<owner>/<repo>/shortener-api:latest` — mutable pointer to current main

The `<commit-sha>` tag is what Jenkins (Week 4) will deploy to staging/prod.

### Run the same checks locally

```bash
pip install flake8 black
# hadolint: install from https://github.com/hadolint/hadolint#install

make ci-local    # runs lint + black + hadolint
make test        # runs pytest inside the api container
```

### Secrets required

None! The workflow uses the auto-provided `GITHUB_TOKEN` for GHCR auth.
Just make sure your repo **Settings → Actions → General → Workflow permissions**
is set to **Read and write permissions**.

### `.dockerignore`

Each service has a `.dockerignore` so the build context excludes `tests/`,
`__pycache__/`, `.git/`, etc. This keeps builds fast and prevents leaking
non-production files into the image.

---

## Roadmap

- [x] **Week 1** — containerization + nginx + docker-compose
- [x] **Week 2** — GitHub Actions CI (lint, test, build, scan, push) *(this commit)*
- [ ] **Week 3** — Helm chart + multi-env values + deploy on minikube
- [ ] **Week 4** — Jenkins CD (staging → smoke → manual approval → prod)
- [ ] **Week 5** — Linux admin scripts + systemd timers (backup, log analysis, cluster health)
- [ ] **Week 6** — polish README, architecture diagrams, screenshots

---

## License

MIT — see [LICENSE](LICENSE).
