# docs/

Dokumentacija kolegija i materijali uz vježbe. Kod pokazuje **što** smo napravili, a ovi dokumenti **zašto** i **kako**. Isti dokumenti nalaze se i u mapi `docs/` tvog repozitorija iz predloška.

## Pročitaj prvo

| Dokument | Što je unutra |
| --- | --- |
| [`ocekivanja.md`](ocekivanja.md) | **počni ovdje** — kako radimo, kako se predaje i boduje, pravila za AI, kako postaviti pitanje, česta pitanja |
| [`hodogram.md`](hodogram.md) | cijeli semestar i tjedni postupak predaje u nekoliko dijagrama, s objašnjenjem |
| [`silabus.md`](silabus.md) | službeni silabus: ishodi učenja, sadržaj predavanja, bodovanje, uvjeti za prolaz, literatura |
| [`popis-projekata.md`](popis-projekata.md) | aplikacije za projekt, minimalni uvjeti i kako predložiti vlastitu |

Plan vježbi tjedan po tjedan je u [README-u repozitorija](../README.md#plan-vježbi).

## Postavljanje i alati

| Dokument | Što je unutra |
| --- | --- |
| [`lab-submission.md`](lab-submission.md) | **svaki lab** — cijeli put od grane do mergea, redom po koracima |
| [`github-education.md`](github-education.md) | kako aktivirati Student Developer Pack i što ako je prijava odbijena |
| [`ghcr-login.md`](ghcr-login.md) | `docker login` u GitHub Container Registry: token, pull, ručni push, česte greške |
| [`git-cheatsheet.md`](git-cheatsheet.md) | sve git i GitHub naredbe: postavljanje, predaja laba, grane, checkpointi, popravljanje grešaka |
| [`../kind/README.md`](../kind/README.md) | lokalni Kubernetes cluster i česti problemi |

## Lekcije po tjednima

Svaki tjedan ima jedan dokument: teorija potrebna za vježbu, koraci koje radimo zajedno, česte greške i zadatak za taj tjedan. Objašnjenje koda linija po liniju nalazi se u README-u mape u kojoj je kod.

| Tjedan | Lekcija | Kod |
| --- | --- | --- |
| 2 | [Linux za ops: health check skripta](week-02-healthcheck.md) | [`scripts/`](../scripts/README.md) |
| 3 | [Git i suradnja: prava aplikacija](week-03-git-aplikacija.md) | [`app/`](../app/README.md) |
| 4 | [Kontejneri I: Dockerfile](week-04-docker.md) | [`app/Dockerfile`](../app/Dockerfile) |
| 5 | [Kontejneri II: Docker Compose](week-05-compose.md) | [`compose.yaml`](../compose.yaml), [`scripts/healthcheck.sh`](../scripts/README.md) |
| 6 | [Continuous Integration](week-06-ci.md) | [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) |
| 7 | [Continuous Delivery: GHCR i checkpoint 1](week-07-cd.md) | [`.github/workflows/ci.yml`](../.github/workflows/ci.yml), [`compose.staging.yaml`](../compose.staging.yaml) |
| 8 | [Configuration management: Ansible](week-08-ansible.md) | [`infra/ansible/`](../infra/ansible/README.md) |
| 9 | [Kubernetes I: od Composea do clustera](week-09-kubernetes.md) | [`k8s/`](../k8s/README.md) |
| 10 | [Kubernetes II: Helm, Ingress i Argo CD](week-10-helm-argocd.md) | [`helm/`](../helm/README.md), [`argocd/`](../argocd/README.md) |

## Predlošci

Ispunjavaš ih u svom repozitoriju.

| Dokument | Kada se koristi |
| --- | --- |
| [`ai-log.md`](ai-log.md) | cijeli semestar, uz svako značajnije korištenje AI alata |
| [`postmortem.md`](postmortem.md) | 14. tjedan, nakon simuliranog incidenta |
