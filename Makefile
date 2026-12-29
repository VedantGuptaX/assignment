ENV ?= dev
TF_DIR := infra/envs/$(ENV)

.PHONY: help up down logs psql backup restore explain tf-fmt tf-validate tf-plan tf-all clean

help: ## Show targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

# Database

up: ## Start Postgres, run migrations + seed
	docker compose up -d
	@code=$$(docker wait $$(docker compose ps -aq migrate)); docker compose logs migrate; test $$code -eq 0

down: ## Stop everything and delete volumes
	docker compose --profile restore down -v

logs: ## Tail database logs
	docker compose logs -f db

psql: ## Open psql on the primary database
	docker compose exec db psql -U $${POSTGRES_USER:-hotel} -d $${POSTGRES_DB:-hotel}

backup: ## Timestamped backup into ./backups
	./scripts/backup.sh

restore: ## Restore latest backup into a fresh instance and verify
	./scripts/restore.sh

explain: ## Report query plan + with/without-index benchmark
	./scripts/explain.sh

# Terraform (ENV=dev|prod)

tf-fmt: ## terraform fmt -check (all)
	terraform fmt -check -recursive infra

tf-validate: ## init + validate for ENV
	cd $(TF_DIR) && terraform init -input=false && terraform validate

tf-plan: tf-validate ## plan -refresh=false for ENV
	cd $(TF_DIR) && terraform plan -refresh=false -input=false

tf-all: tf-fmt ## fmt + validate + plan for dev and prod
	$(MAKE) tf-plan ENV=dev
	$(MAKE) tf-plan ENV=prod

clean: ## Remove local Terraform working dirs and backups
	rm -rf infra/envs/*/.terraform infra/envs/*/terraform.tfstate* infra/envs/*/tfplan infra/envs/*/plan.* backups
