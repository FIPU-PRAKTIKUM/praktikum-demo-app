# Praktikum — ogledna aplikacija (demo-app)

Ovo je aplikacija koju nastavnik gradi uživo na vježbama. Svaki tjedan dobiva novi sloj infrastrukture — isti koji ti taj tjedan dodaješ na svoju aplikaciju u vlastitom repozitoriju.

Aplikacija je **URL shortener** (API + PostgreSQL + Redis) i zato nije na popisu aplikacija za studente. Do 3. tjedna ovdje je placeholder API iz predloška.

**Ovdje se ništa ne predaje.** Svoj projekt radiš i predaješ u repozitoriju napravljenom iz predloška `praktikum-project-template`. Isti dokumenti iz `docs/` nalaze se i tamo.

---

## Sadržaj

**Kreni ovdje**

1. [Što se od tebe očekuje](docs/ocekivanja.md) — **pročitaj cijelo prije prvog termina.** Predaja, bodovanje, pravila za AI, kako postaviti pitanje, česta pitanja.
2. [Hodogram](docs/hodogram.md) — cijeli semestar i tjedni postupak predaje u dijagramima, s objašnjenjem.
3. [Kako koristiti ovaj repo](#kako-koristiti-ovaj-repo) — kako pogledati stanje nakon bilo kojeg tjedna.

**O kolegiju**

| Dokument | Kad ti treba |
| --- | --- |
| [Plan vježbi](#plan-vježbi) | svaki tjedan — tema, kod i zadatak |
| [Silabus](docs/silabus.md) | službeni opis kolegija: ishodi, bodovanje, uvjeti za prolaz, literatura |
| [Popis projekata](docs/popis-projekata.md) | 1.–2. tjedan — odabir aplikacije |

**Upute i alati**

| Dokument | Kad ti treba |
| --- | --- |
| [GitHub Education](docs/github-education.md) | prije prvog termina |
| [Git šalabahter](docs/git-cheatsheet.md) | stalno — sve git i GitHub naredbe |
| [kind cluster](kind/README.md) | 1. tjedan i od 9. tjedna |
| Lekcije po tjednima | [2. tjedan](docs/week-02-healthcheck.md) · [3. tjedan](docs/week-03-git-aplikacija.md) · ostale stižu tijekom semestra ([popis](docs/README.md#lekcije-po-tjednima)) |

**Predlošci** (ispunjavaš ih u svom repou): [AI log](docs/ai-log.md) · [Postmortem](docs/postmortem.md)

**Kod po mapama** — svaka mapa ima `README.md` s objašnjenjem linija po liniju: [`app/`](app/README.md) · [`scripts/`](scripts/README.md) · [`kind/`](kind/README.md) · [`infra/ansible/`](infra/ansible/README.md) · [`k8s/`](k8s/README.md) · [`helm/`](helm/README.md) · [`argocd/`](argocd/README.md) · [`monitoring/`](monitoring/README.md)

**U ovom README-u:** [Kako koristiti ovaj repo](#kako-koristiti-ovaj-repo) · [Plan vježbi](#plan-vježbi) · [Pokretanje](#pokretanje)

---

## Kako koristiti ovaj repo

Nakon svake vježbe stanje repozitorija označeno je git tagom `week-XX`. Ako si izostao ili zapeo, pogledaj točno ono što smo napravili na satu:

```bash
git clone <url-ovog-repozitorija>
cd praktikum-demo-app
git checkout week-02            # stanje nakon 2. tjedna
git diff week-01 week-02        # što je točno dodano taj tjedan
git checkout main               # povratak na najnovije stanje
```

Svaka mapa ima svoj `README.md`: što je u njoj, zašto postoji i objašnjenje koda linija po liniju. Lekcije uz vježbe su u [`docs/`](docs/).

---

## Plan vježbi

| Tj. | Tema | Gdje u repou | Lab | Tag | Stanje |
| --- | --- | --- | --- | --- | --- |
| 1 | [Uvod u DevOps](#1-tjedan--uvod-u-devops) | [`kind/`](kind/), [`scripts/`](scripts/) | setup | `week-01` | gotovo |
| 2 | [Linux za ops](#2-tjedan--linux-za-ops) | [`scripts/`](scripts/) | `lab-02` | `week-02` | gotovo |
| 3 | [Git i suradnja](#3-tjedan--git-i-suradnja) | [`app/`](app/) | `lab-03` | `week-03` | planirano |
| 4 | [Kontejneri I](#4-tjedan--kontejneri-i) | [`app/`](app/) | `lab-04` | `week-04` | planirano |
| 5 | [Kontejneri II](#5-tjedan--kontejneri-ii) | [`compose.yaml`](compose.yaml) | `lab-05` | `week-05` | planirano |
| 6 | [Continuous Integration](#6-tjedan--continuous-integration) | [`.github/workflows/`](.github/workflows/) | `lab-06` | `week-06` | planirano |
| 7 | [Continuous Delivery](#7-tjedan--continuous-delivery) | [`.github/workflows/`](.github/workflows/) | `lab-07` | `week-07` | planirano |
| 8 | [Configuration management](#8-tjedan--configuration-management) | [`infra/ansible/`](infra/ansible/) | `lab-08` | `week-08` | planirano |
| 9 | [Kubernetes I](#9-tjedan--kubernetes-i) | [`k8s/`](k8s/) | `lab-09` | `week-09` | planirano |
| 10 | [Kubernetes II](#10-tjedan--kubernetes-ii) | [`helm/`](helm/), [`argocd/`](argocd/) | `lab-10` | `week-10` | planirano |
| 11 | [Otvoreno](#11-tjedan--otvoreno) | — | `lab-11` | `week-11` | otvoreno |
| 12 | [Observability](#12-tjedan--observability) | [`monitoring/`](monitoring/), [`app/`](app/) | `lab-12` | `week-12` | planirano |
| 13 | [DevSecOps](#13-tjedan--devsecops) | [`.github/workflows/`](.github/workflows/) | `lab-13` | `week-13` | planirano |
| 14 | [AI u DevOps praksi](#14-tjedan--ai-u-devops-praksi) | [`docs/`](docs/) | `lab-14` | `week-14` | planirano |
| 15 | [Obrane](#15-tjedan--obrane) | cijeli repo | obrana | `final` | planirano |

Checkpointi: tag `checkpoint-1` u 7. tjednu i `checkpoint-2` u 13. tjednu stavljaš na **svoj** repo.

---

### 1. tjedan — Uvod u DevOps

- **Na vježbama:** instalacija WSL2 i alata, repo iz predloška, `make check`, `make cluster-up`; pregled kako će demo-app izgledati na kraju semestra.
- **Kod:** [`kind/`](kind/) — konfiguracija lokalnog clustera objašnjena linija po liniju; [`scripts/check-env.sh`](scripts/check-env.sh) — provjera alata; [`Makefile`](Makefile) — naredbe koje koristimo cijeli semestar.
- **Zadatak:** setup checklist (ne boduje se, ali bez njega ne možeš predati nijedan lab).

### 2. tjedan — Linux za ops

- **Na vježbama:** bash skripta koja provjerava `/health` svih servisa i javlja grešku; cron; troubleshooting servisa kroz logove.
- **Kod:** [`scripts/healthcheck.sh`](scripts/healthcheck.sh) · objašnjenje linija po liniju u [`scripts/README.md`](scripts/README.md).
- **Lekcija:** [`docs/week-02-healthcheck.md`](docs/week-02-healthcheck.md).
- **Zadatak `lab-02`:** vlastita bash skripta za automatizaciju u `scripts/` svog repozitorija.

### 3. tjedan — Git i suradnja

- **Na vježbama:** placeholder API zamijenim URL shortenerom preko grane i pull requesta; pokažem code review i uključim branch protection na `main`.
- **Kod:** [`app/`](app/) — shortener API + PostgreSQL + Redis, s testovima · objašnjenje u [`app/README.md`](app/README.md).
- **Lekcija:** [`docs/week-03-git-aplikacija.md`](docs/week-03-git-aplikacija.md).
- **Zadatak `lab-03`:** vlastita aplikacija s najmanje 3 komponente, `/health` na svakom servisu, testovi, branch protection.

### 4. tjedan — Kontejneri I

- **Na vježbama:** Dockerfile za API — prvo naivni, pa multi-stage i non-root; usporedba veličine imagea.
- **Kod:** [`app/Dockerfile`](app/Dockerfile), [`app/.dockerignore`](app/.dockerignore).
- **Lekcija:** [`docs/week-04-docker.md`](docs/week-04-docker.md).
- **Zadatak `lab-04`:** Dockerfile s imageom manjim od 300 MB koji ne radi kao root.

### 5. tjedan — Kontejneri II

- **Na vježbama:** `compose.yaml` za cijeli stack — healthcheck, `depends_on`, volumeni, `.env`. Skripta iz 2. tjedna dobiva nove servise.
- **Kod:** [`compose.yaml`](compose.yaml), [`.env.example`](.env.example), [`scripts/healthcheck.sh`](scripts/healthcheck.sh).
- **Lekcija:** [`docs/week-05-compose.md`](docs/week-05-compose.md).
- **Zadatak `lab-05`:** cijeli stack se diže s `docker compose up`.

### 6. tjedan — Continuous Integration

- **Na vježbama:** GitHub Actions — lint, testovi, build imagea; namjerno slomljen test da se vidi crveni pipeline.
- **Kod:** [`.github/workflows/ci.yml`](.github/workflows/ci.yml).
- **Lekcija:** [`docs/week-06-ci.md`](docs/week-06-ci.md).
- **Zadatak `lab-06`:** build imagea u CI-ju na svaki PR.

### 7. tjedan — Continuous Delivery

- **Na vježbama:** push imagea u GHCR na merge u `main`, tagovi `sha` i `latest`, `permissions`; postavljanje taga `checkpoint-1`.
- **Kod:** job `publish` u [`.github/workflows/ci.yml`](.github/workflows/ci.yml); `APP_VERSION` iz [`app/main.py`](app/main.py) dobiva git SHA; [`compose.staging.yaml`](compose.staging.yaml) pokreće objavljeni image umjesto lokalnog builda.
- **Lekcija:** [`docs/week-07-cd.md`](docs/week-07-cd.md).
- **Zadatak `lab-07`:** push u GHCR + tag `checkpoint-1` na svom repou.

### 8. tjedan — Configuration management

- **Na vježbama:** Ansible konfigurira „server” (Ubuntu kontejner sa SSH-om) od nule: paketi, korisnik, PostgreSQL, Redis i API pod supervisorom. Inventory, ad-hoc naredbe, playbook, role, templateovi, handleri, Ansible Vault; drugo pokretanje daje `changed=0`.
- **Kod:** [`infra/ansible/`](infra/ansible/) · objašnjenje linija po liniju u [`infra/ansible/README.md`](infra/ansible/README.md).
- **Lekcija:** [`docs/week-08-ansible.md`](docs/week-08-ansible.md).
- **Zadatak `lab-08`:** idempotentan playbook s rolama i vaultom koji na čistom serveru digne tvoj stack.

### 9. tjedan — Kubernetes I

- **Na vježbama:** od `compose.yaml` do manifesta: Deployment, StatefulSet s diskom, Service, ConfigMap, Secret, probe i resursi. Replike, self-healing, rolling update. Debugging pet namjerno pokvarenih podova s `kubectl describe` i `kubectl logs`: troubleshooting postupak iz 2. tjedna, samo s `kubectl`.
- **Kod:** [`k8s/`](k8s/) · objašnjenje linija po liniju u [`k8s/README.md`](k8s/README.md); cluster iz [`kind/`](kind/).
- **Lekcija:** [`docs/week-09-kubernetes.md`](docs/week-09-kubernetes.md).
- **Zadatak `lab-09`:** cijeli stack projekta radi na kind clusteru, s probama, resursima i lozinkom izvan gita.

### 10. tjedan — Kubernetes II

- **Na vježbama:** Helm chart iz manifesta (`values-dev` / `values-prod`), install, upgrade, rollback; Ingress s Traefikom na `http://localhost`; Argo CD `Application`: commit u `helm/` i automatski sync, ručna izmjena na clusteru kao primjer drifta.
- **Kod:** [`helm/`](helm/), [`argocd/`](argocd/); ingress koristi portove iz [`kind/kind-config.yaml`](kind/kind-config.yaml).
- **Lekcija:** [`docs/week-10-helm-argocd.md`](docs/week-10-helm-argocd.md).
- **Zadatak `lab-10`:** Helm chart + Argo CD GitOps.

### 11. tjedan — Otvoreno

- Tema se određuje naknadno (Kubernetes je pomaknut na 9. i 10. tjedan, Infrastructure as Code je izbačen zbog vremena).

### 12. tjedan — Observability

- **Na vježbama:** `/metrics` u API-ju, Prometheus, Grafana dashboard, alert na error rate; simulirani val 500-ica. Health check iz 2. tjedna postaje pravi alerting.
- **Kod:** [`monitoring/`](monitoring/), `/metrics` u [`app/`](app/).
- **Zadatak `lab-12`:** dashboard, alert i zapisan SLO.

### 13. tjedan — DevSecOps

- **Na vježbama:** Trivy i gitleaks u pipelineu; namjerno ranjiv base image i procurjeli token da pipeline padne; postavljanje taga `checkpoint-2`.
- **Kod:** [`.github/workflows/ci.yml`](.github/workflows/ci.yml), [`.gitignore`](.gitignore).
- **Zadatak `lab-13`:** security u pipelineu + tag `checkpoint-2` na svom repou.

### 14. tjedan — AI u DevOps praksi

- **Na vježbama:** simulirani incident na demo-appu (npr. Redis pada), troubleshooting uz AI uživo, zajedno pišemo postmortem.
- **Kod:** [`docs/postmortem.md`](docs/postmortem.md), [`docs/ai-log.md`](docs/ai-log.md).
- **Zadatak `lab-14`:** postmortem incidenta na svojoj aplikaciji.

### 15. tjedan — Obrane

- Završna prezentacija i obrana: demo pipelinea od commita do deploya i objašnjenje vlastitog koda.

---

## Pokretanje

```bash
make help                   # popis svih naredbi
make install                # jednom: .venv + ovisnosti
source .venv/bin/activate   # u svakom novom terminalu
make run                    # API na http://localhost:8000
make test                   # testovi
```
