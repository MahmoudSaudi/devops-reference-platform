# DevOps Reference Platform - convenience targets.
# Run `make <target>` from the project root.

.PHONY: up down restart logs ps build test clean smoke init-db help

help:  ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

up:  ## Build and start all services in background
	docker compose up --build -d

down:  ## Stop all services
	docker compose down

restart:  ## Restart all services
	docker compose restart

logs:  ## Tail logs from all services
	docker compose logs -f --tail=50

ps:  ## Show running containers
	docker compose ps

build:  ## Rebuild all images without cache
	docker compose build --no-cache

test:  ## Run API unit tests in a throwaway container
	docker compose run --rm --no-deps api sh -c "pip install pytest && pytest tests/ -v"

smoke:  ## Hit /health through nginx (the real entry point)
	@curl -s http://localhost:8080/health ; echo

init-db:  ## Force-create the urls table
	docker compose exec api python -c "from app import init_db; init_db(); print('OK')"

clean:  ## WARNING: remove containers, volumes, AND images
	docker compose down -v --rmi all
