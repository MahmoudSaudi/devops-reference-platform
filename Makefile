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
# ===== Kubernetes =====
# Requires: kubectl + helm + minikube (for local dev)
# Install helm:   https://helm.sh/docs/intro/install/
# Install minikube: https://minikube.sigs.k8s.io/docs/start/

K8S_NAMESPACE ?= shortener-dev
K8S_RELEASE   ?= shortener

k8s-dev:  ## One-shot local dev: start minikube, build images, helm install
	./scripts/k8s-dev.sh

k8s-deploy:  ## helm install (assumes images already built in minikube)
	helm upgrade --install $(K8S_RELEASE) ./helm \
	        --namespace $(K8S_NAMESPACE) --create-namespace \
	        --values ./helm/values-dev.yaml \
	        --wait --timeout 120s

k8s-upgrade:  ## helm upgrade after a code/chart change
	helm upgrade --install $(K8S_RELEASE) ./helm \
	        --namespace $(K8S_NAMESPACE) \
	        --values ./helm/values-dev.yaml

k8s-down:  ## helm uninstall
	helm uninstall $(K8S_RELEASE) --namespace $(K8S_NAMESPACE)

k8s-status:  ## kubectl get pods + svc + hpa
	@kubectl -n $(K8S_NAMESPACE) get pods
	@echo "---"
	@kubectl -n $(K8S_NAMESPACE) get svc
	@echo "---"
	@kubectl -n $(K8S_NAMESPACE) get hpa 2>/dev/null || true

k8s-rollback:  ## helm rollback to previous revision
	helm rollback $(K8S_RELEASE) --namespace $(K8S_NAMESPACE)
	@helm history $(K8S_RELEASE) --namespace $(K8S_NAMESPACE)

k8s-port-forward:  ## Forward minikube nginx service to localhost:8081
	kubectl -n $(K8S_NAMESPACE) port-forward svc/$(K8S_RELEASE)-nginx 8081:80
