.PHONY: up down restart logs ps build test clean smoke init-db ci-local lint black hadolint help

help:
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

up:
	docker compose up --build -d

down:
	docker compose down

restart:
	docker compose restart

logs:
	docker compose logs -f --tail=50

ps:
	docker compose ps

build:
	docker compose build --no-cache

test:  ## Run API unit tests in a throwaway container
	docker compose run --rm --no-deps \
	  -v "$$PWD/api/tests:/app/tests:ro" \
	  api sh -c "pip install -q pytest && pytest tests/ -v"

smoke:
	@curl -s http://localhost:8081/health ; echo

init-db:
	docker compose exec api python -c "from app import init_db; init_db(); print('OK')"

clean:
	docker compose down -v --rmi all

lint:
	@if command -v flake8 >/dev/null 2>&1; then \
		flake8 api/ redirect/; \
	else \
		echo ">> flake8 not found → running in docker"; \
		docker run --rm -v "$$PWD:/w" -w /w python:3.11-slim \
			sh -c "pip install -q flake8 && flake8 api/ redirect/"; \
	fi

black:
	@if command -v black >/dev/null 2>&1; then \
		black --check --line-length=100 api/ redirect/; \
	else \
		echo ">> black not found → running in docker"; \
		docker run --rm -v "$$PWD:/w" -w /w python:3.11-slim \
			sh -c "pip install -q black && black --check --line-length=100 api/ redirect/"; \
	fi

hadolint:
	@for f in api/Dockerfile redirect/Dockerfile nginx/Dockerfile; do \
		echo ">> hadolint $$f"; \
		docker run --rm -i hadolint/hadolint hadolint - < $$f || exit $$?; \
	done

ci-local: lint black hadolint
	@echo "==> All local CI checks passed."
