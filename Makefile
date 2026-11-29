.PHONY: help check install test lint run cluster-up cluster-down server-up server-down

CLUSTER := praktikum

help:            ## Popis naredbi
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-14s %s\n", $$1, $$2}'

check:           ## Provjeri jesu li svi alati instalirani
	@bash scripts/check-env.sh

install:         ## Napravi .venv i instaliraj ovisnosti (zatim: source .venv/bin/activate)
	python3 -m venv .venv
	.venv/bin/pip install -r app/requirements-dev.txt

lint:            ## Lint Python koda
	ruff check app

test:            ## Pokreni testove
	python -m pytest -q

run:             ## Pokreni API lokalno bez Dockera (http://localhost:8000), s varijablama iz .env
	cd app && uvicorn main:app --reload --host 0.0.0.0 --port 8000 $(if $(wildcard .env),--env-file ../.env)

cluster-up:      ## Podigni lokalni kind cluster
	kind create cluster --config kind/kind-config.yaml
	kubectl cluster-info --context kind-$(CLUSTER)

cluster-down:    ## Obriši lokalni kind cluster
	kind delete cluster --name $(CLUSTER)

# --- Ansible (8. tjedan) ------------------------------------------------------
ANSIBLE_DIR := infra/ansible
SERVER      := praktikum-server
SERVER_NET  := praktikum-ansible
# ime:ssh-port:port-na-računalu:port-u-kontejneru. Isto mora pisati u infra/ansible/inventory.ini.
# web1/web2: nginx (80) na 8081/8082; db1: PostgreSQL (5432) na 5433, da ne smeta lokalnom Postgresu.
SERVERS     := web1:2221:8081:80 web2:2222:8082:80 db1:2223:5433:5432

server-up:       ## Digni tri čista Ubuntu "servera" za Ansible: web1, web2, db1 (SSH 2221-2223)
	@test -f $(ANSIBLE_DIR)/.ssh/id_ed25519 || (mkdir -p $(ANSIBLE_DIR)/.ssh && ssh-keygen -q -t ed25519 -N '' -C ansible-praktikum -f $(ANSIBLE_DIR)/.ssh/id_ed25519)
	docker build -q -t $(SERVER) $(ANSIBLE_DIR)/server
	@docker network inspect $(SERVER_NET) >/dev/null 2>&1 || docker network create $(SERVER_NET) >/dev/null
	@for s in $(SERVERS); do \
	  name=$${s%%:*}; r=$${s#*:}; ssh=$${r%%:*}; r=$${r#*:}; host=$${r%%:*}; port=$${r#*:}; \
	  docker run -d --name $(SERVER)-$$name --hostname $$name --network $(SERVER_NET) \
	    -p $$ssh:22 -p $$host:$$port \
	    -e SSH_PUBLIC_KEY="$$(cat $(ANSIBLE_DIR)/.ssh/id_ed25519.pub)" $(SERVER) >/dev/null \
	  && echo "$$name: ssh localhost:$$ssh, port $$port na localhost:$$host"; \
	done

server-down:     ## Obriši sve "servere" (sve što je Ansible napravio nestaje)
	@for s in $(SERVERS); do docker rm -f $(SERVER)-$${s%%:*} >/dev/null 2>&1 || true; done
	@docker network rm $(SERVER_NET) >/dev/null 2>&1 || true
	@echo "serveri obrisani"

