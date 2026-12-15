.PHONY: help check install test lint run cluster-up cluster-down k8s-secret ingress-up argocd-up argocd-app argocd-ui argocd-password server-up server-down

CLUSTER := praktikum

help:            ## Popis naredbi
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-16s %s\n", $$1, $$2}'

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

# --- Kubernetes (9. i 10. tjedan) --------------------------------------------
NS ?= default
# Zaključane verzije chartova: isti rezultat danas i na satu. Nadogradnja = promjena ovdje.
TRAEFIK_CHART := 43.0.1
ARGOCD_CHART  := 10.20.4
APP_URL       ?= http://localhost

k8s-secret:      ## Secret shortener-db iz .env (lozinka ne ide u git); NS=shortener za Argo CD
	@test -f .env || (echo "Nema .env. Prvo: cp .env.example .env" && exit 1)
	@kubectl get namespace $(NS) >/dev/null 2>&1 || kubectl create namespace $(NS)
	kubectl -n $(NS) create secret generic shortener-db \
	  --from-literal=POSTGRES_USER="$$(sed -n 's/^POSTGRES_USER=//p' .env)" \
	  --from-literal=POSTGRES_PASSWORD="$$(sed -n 's/^POSTGRES_PASSWORD=//p' .env)" \
	  --dry-run=client -o yaml | kubectl apply -f -

ingress-up:      ## Ingress controller (Traefik) na portovima 80/443 tvog računala
	helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1 || true
	helm repo update traefik >/dev/null
	helm upgrade --install traefik traefik/traefik --version $(TRAEFIK_CHART) -n traefik --create-namespace \
	  -f kind/traefik-values.yaml --wait

argocd-up:       ## Argo CD u namespaceu argocd; UI: make argocd-ui
	helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
	helm repo update argo >/dev/null
	helm upgrade --install argocd argo/argo-cd --version $(ARGOCD_CHART) -n argocd --create-namespace \
	  -f argocd/argocd-values.yaml --wait
	@echo "admin lozinka: $$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"

argocd-app:      ## Aplikacija kroz Argo CD: Secret, Application i čekanje dok ne odgovara
	@$(MAKE) --no-print-directory k8s-secret NS=shortener
	kubectl apply -f argocd/application.yaml
	kubectl -n argocd wait application/shortener --for=jsonpath='{.status.sync.status}'=Synced --timeout=180s
	kubectl -n argocd wait application/shortener --for=jsonpath='{.status.health.status}'=Healthy --timeout=300s
	@echo "čekam odgovor na $(APP_URL)/health"; for i in $$(seq 1 150); do \
	  curl -fsS -m 3 $(APP_URL)/health >/dev/null 2>&1 && echo "radi: $(APP_URL)/health · sučelje: make argocd-ui" && exit 0; sleep 2; \
	done; echo "aplikacija ne odgovara: kubectl -n shortener get pods (i je li pokrenut make ingress-up?)"; exit 1

argocd-password: ## Ispiši početnu admin lozinku za Argo CD
	@kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

argocd-ui:       ## Otvori Argo CD UI na http://localhost:8080 (Ctrl+C za kraj)
	@echo "http://localhost:8080/applications/argocd/shortener · korisnik admin · lozinka: make argocd-password"
	kubectl -n argocd port-forward svc/argocd-server 8080:80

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

