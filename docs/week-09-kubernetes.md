# 9. tjedan — Kubernetes I: od Composea do clustera

U 5. tjednu Compose je digao cijeli stack jednom naredbom, ali na **jednom računalu**, i ako je kontejner pao, ostao je dolje dok ga netko ne digne. Kubernetes radi isti posao na **clusteru**: opišeš koliko čega treba biti, a on to stanje **stalno održava**. Pod padne, Kubernetes digne novi. Node nestane, podovi se presele. Ti ne pokrećeš kontejnere, nego mijenjaš opis.

Na kraju ovog tjedna trebao bi znati:

- objasniti što radi control plane, a što node, i što znači da je Kubernetes **deklarativan**,
- napisati `Deployment`, `Service`, `ConfigMap` i `Secret` i povezati ih labelima,
- razlikovati `readinessProbe` i `livenessProbe` i postaviti `resources`,
- deployati aplikaciju s bazom i cacheom na kind cluster,
- pronaći zašto pod ne radi: `get`, `describe`, `logs`, `events`.

---

## 1. Kako Kubernetes radi

| Dio | Što radi |
| --- | --- |
| **cluster** | skup strojeva (nodeova) kojima Kubernetes upravlja kao jednim |
| **control plane** | „mozak”: API server (sve ide kroz njega, i `kubectl`), etcd (baza stanja), scheduler (bira node za pod), controlleri (održavaju stanje) |
| **node** | stroj na kojem se vrte kontejneri; na njemu radi **kubelet**, agent koji pokreće podove koje mu control plane dodijeli |
| **kubectl** | tvoj alat: šalje YAML API serveru i čita stanje |

Kind cluster iz 1. tjedna ima **jedan node** koji je i control plane i worker. U produkciji su to odvojeni strojevi, ali YAML je isti.

### Deklarativno: željeno i stvarno stanje

Isto kao Ansible u 8. tjednu: ne pišeš korake, nego **kakvo stanje treba biti**. Razlika je u tome što Ansible stanje provjeri kad ga pokreneš, a Kubernetes ga provjerava **neprestano**:

```text
željeno stanje (YAML, "2 replike")  ──►  controller uspoređuje  ◄──  stvarno stanje (radi 1 pod)
                                               │
                                               ▼
                                        razlika? digni još 1 pod
```

To je **reconcile petlja** (control loop). Zato `kubectl delete pod` ne „gasi aplikaciju”: Deployment primijeti da fali jedan pod i odmah digne novi.

---

## 2. Objekti

| Objekt | Što je | U Composeu |
| --- | --- | --- |
| **Pod** | jedan ili više kontejnera koji dijele mrežu; najmanja jedinica. Pod je potrošan: umre i ne vraća se, dolazi novi | jedan kontejner |
| **Deployment** | „neka uvijek radi N podova iz ovog predloška”; radi i rolling update | servis s `restart` i `deploy.replicas` |
| **StatefulSet** | kao Deployment, ali svaki pod ima stalno ime (`db-0`) i **svoj disk** | servis s volumenom |
| **Service** | stalna adresa (DNS ime) ispred podova; dijeli promet između podova koji su spremni | ime servisa u mreži (`db`, `cache`) |
| **ConfigMap** | konfiguracija koja nije tajna, kao varijable okruženja | `environment` |
| **Secret** | lozinke i tokeni; isto kao ConfigMap, ali odvojeno i s drugim pravima | `.env` s lozinkom |
| **PersistentVolumeClaim** | „treba mi 1 GiB diska”; cluster ga sam napravi | `volumes` |

### Labeli povezuju sve

Deployment i Service ne znaju za podove po imenu, nego po **labelu**. Deployment kaže „moji su podovi s `app: api`”, a Service kaže „šaljem promet podovima s `app: api`”:

```yaml
# Deployment                         # Service
spec:                                spec:
  selector:                            selector:
    matchLabels: { app: api }            app: api       # ← isti label
  template:
    metadata:
      labels: { app: api }           # ← label novih podova
```

Ako se labeli ne poklapaju, Service nema kome slati promet. Provjera: `kubectl describe svc api`, redak `Endpoints` (prazno = labeli se ne poklapaju ili nijedan pod nije Ready).

---

## 3. Od `compose.yaml` do manifesta

Isti stack, isti pojmovi, drugi zapis. Kod je u [`k8s/`](../k8s/), objašnjenje linija po liniju u [README-u](../k8s/README.md).

| `compose.yaml` | `k8s/` |
| --- | --- |
| `services.api` + `image` | `api.yaml`: Deployment + Service |
| `services.db` + `volumes: pgdata` | `db.yaml`: StatefulSet + PVC + Service |
| `services.cache` | `cache.yaml`: Deployment + Service |
| `environment: POSTGRES_HOST: db` | `configmap.yaml` |
| `env_file: .env` (lozinka) | Secret `shortener-db` (`make k8s-secret`), **nije u gitu** |
| `healthcheck` | `readinessProbe` |
| `depends_on: condition: service_healthy` | nema; API se restarta dok baza ne bude spremna, a Service ga ne koristi dok nije Ready |
| `ports: "8000:8000"` | `kubectl port-forward` danas, Ingress sljedeći tjedan |

Image API-ja je onaj koji je CI objavio u GHCR u 7. tjednu, s tagom **punog SHA-a**:

```yaml
image: ghcr.io/fipu-praktikum/praktikum-demo-app:bfa079d4ee815df90c0d91c42c4d1254aefc34b4
```

Ne `:latest`. S `latest` se ne zna što je pokrenuto, a node koji već ima stari `latest` ne povuče novi.

---

## 4. Deploy

> Naredbe možeš kopirati cijeli blok odjednom. Ako ti zsh na macOS-u javi `command not found: #`, jednom pokreni `setopt interactivecomments` (komentari iza `#`).

```bash
make cluster-up                 # ako cluster još ne radi
kubectl get nodes               # 1 node, Ready

cp .env.example .env            # ako ga još nemaš; promijeni lozinku
make k8s-secret                 # Secret shortener-db iz .env
kubectl apply -f k8s/           # sve datoteke iz mape (ne ulazi u podmape)
kubectl rollout status deploy/api --timeout=180s
kubectl get pods                # svi Running 1/1
```

Ako želiš gledati uživo, u drugom terminalu pokreni `kubectl get pods -w` (Ctrl+C za kraj).

Prvih desetak sekundi API pod može pasti jednom ili dvaput (`RESTARTS 1`) jer baza još nije spremna. To je u redu: Kubernetes ga restarta dok baza ne proradi. Za to vrijeme pod nije Ready, pa ne dobiva promet.

```bash
kubectl get deploy,statefulset,svc,configmap,secret,pvc
```

U drugom terminalu (ostaje otvoren):

```bash
kubectl port-forward svc/api 8000:8000
```

U prvom:

```bash
curl localhost:8000/health
curl -X POST localhost:8000/shorten -H 'content-type: application/json' -d '{"url":"https://fipu.unipu.hr"}'
```

### Replike i Service

`api` ima dvije replike, a `/health` vraća `host`, ime poda koji je odgovorio. **`port-forward` ide uvijek na jedan te isti pod**, pa raspodjelu treba gledati iznutra, iz clustera:

```bash
kubectl run curl --rm -i --restart=Never --image=curlimages/curl -- \
  sh -c 'sleep 2; for i in 1 2 3 4 5 6; do curl -s api:8000/health; echo; done'
```

U izlazu se izmjenjuju dva imena podova. `api` je DNS ime Servicea: svaki pod u clusteru ga može koristiti, kao što je u Composeu `db` bilo ime servisa.

### Self-healing i skaliranje

```bash
kubectl delete pod -l app=api --wait=false # obriši oba API poda, pa odmah:
kubectl get pods                           # novi pod se već diže
kubectl scale deploy/api --replicas=4      # ručno; izmjena nije u YAML-u!
kubectl apply -f k8s/                      # YAML kaže 2 → vraća se na 2
```

Zadnja naredba pokazuje isto što i u Ansibleu: **YAML je izvor istine**. Sljedeći tjedan to radi Argo CD automatski.

### Rolling update

Nova verzija je drugi tag imagea. Ovdje za probu stariji SHA iz GHCR-a, bez izmjene datoteke (`sed` mijenja samo ono što ide u `apply`):

```bash
sed 's/bfa079d4ee815df90c0d91c42c4d1254aefc34b4/e6f6370ed5ae3485cd8a16c6fe283f6e4812185e/' k8s/api.yaml | kubectl apply -f -
kubectl rollout status deploy/api          # novi podovi se dižu jedan po jedan, stari se gase
kubectl rollout undo deploy/api            # vrati prethodnu verziju
```

---

## 5. Probe i resursi

```yaml
readinessProbe:            # smije li pod dobivati promet?
  httpGet: { path: /health, port: 8000 }
livenessProbe:             # je li proces živ, ili ga treba restartati?
  httpGet: { path: /, port: 8000 }
```

| | readiness | liveness |
| --- | --- | --- |
| kad padne | pod se **makne iz Servicea**, ali radi dalje | pod se **restarta** |
| za | „trenutno ne mogu služiti” (baza nedostupna) | „zaglavio sam i neću se oporaviti” |
| kod nas | `/health`: provjerava bazu i Redis | `/`: odgovara dok god proces radi |

**Zašto liveness nije `/health`?** Kad padne baza, `/health` vraća 503. Da je to liveness probe, Kubernetes bi restartao sve API podove, a novi bi opet pali jer baze još nema. Restart API-ja ne popravlja bazu, samo dodaje buku.

```yaml
resources:
  requests: { cpu: 50m, memory: 96Mi }   # rezervacija: scheduler traži node koji toliko ima slobodno
  limits: { memory: 256Mi }              # strop: iznad ovoga kernel ubije proces (OOMKilled)
```

`50m` je 50 milicoreova, 5 % jedne jezgre. CPU limit namjerno nije postavljen: pri prekoračenju CPU-a proces se samo uspori, a uspori se i kad nema potrebe.

---

## 6. ConfigMap i Secret

```bash
kubectl get configmap shortener-config -o yaml
kubectl get secret shortener-db -o yaml
kubectl get secret shortener-db -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d
```

Vrijednosti u Secretu su **base64**, a base64 **nije enkripcija**: svatko s pravom čitanja ga dekodira jednom naredbom. Zato Secret s pravom lozinkom **ne ide u git**, ni kao YAML. `make k8s-secret` ga napravi iz `.env`, koji je u `.gitignore`. Kako se tajne sigurno drže u gitu (Sealed Secrets, External Secrets) radimo u 13. tjednu.

---

## 7. Debugging: isti postupak kao u 2. tjednu

**Simptom → stanje → događaji → logovi → popravak → provjera.**

```bash
kubectl get pods                         # 1. STATUS i READY
kubectl describe pod <pod>               # 2. Events na dnu: što je Kubernetes pokušao i zašto nije uspio
kubectl logs <pod>                       # 3. što je aplikacija ispisala
kubectl logs <pod> --previous            #    …prije zadnjeg pada, ako se kontejner upravo ponovno pokrenuo
kubectl get events --sort-by=.lastTimestamp
```

| STATUS | Što znači | Gdje piše zašto |
| --- | --- | --- |
| `ErrImagePull` / `ImagePullBackOff` | image se ne može povući: krivi tag, privatni paket | `describe pod` → Events |
| `CrashLoopBackOff` | kontejner se pokrene i padne, Kubernetes čeka sve dulje između pokušaja | `logs`, ili `logs --previous` ako je prazan |
| `Running`, READY `0/1` | proces radi, ali readiness probe pada; nema prometa | `describe pod` → `Readiness probe failed` |
| `Pending` | scheduler ne nalazi node: premalo CPU-a ili memorije, PVC ne postoji | `describe pod` → `FailedScheduling` |
| `OOMKilled` | proces je prešao `limits.memory` | `describe pod` → `Last State: Terminated, Reason: OOMKilled` |
| `CreateContainerConfigError` | fali ConfigMap ili Secret, ili `runAsNonRoot` bez UID-a | `describe pod` → Events |

### Vježba: pet pokvarenih podova

U [`k8s/vjezbe/`](../k8s/vjezbe/) je pet Deploymenta koji su namjerno pokvareni, svaki na drugi način. Pokreni jedan po jedan i pronađi uzrok **samo naredbama iz tablice**, bez gledanja u YAML:

```bash
kubectl apply -f k8s/vjezbe/01-pokvaren.yaml
kubectl get pods
kubectl describe pod -l app=01-pokvaren
kubectl delete -f k8s/vjezbe/01-pokvaren.yaml
```

Zapiši za svaki: STATUS, naredbu koja je otkrila uzrok, i redak iz izlaza koji to pokazuje.

---

## 8. AI kutak

AI piše manifeste brzo i rado. Provjeri:

- **`image: …:latest`** ili image koji ne postoji (izmišljeni tag ili registry).
- **Nema proba ni `resources`.** Radi, ali ne zadovoljava lab i ne preživi prvi problem.
- **`livenessProbe` na `/health` koji provjerava bazu.** Pada baza → restartaju se svi podovi aplikacije.
- **Lozinka u ConfigMapu ili Secret s pravom lozinkom u gitu.**
- **Zastarjeli `apiVersion`** (`extensions/v1beta1`, `apps/v1beta2`). Provjera: `kubectl explain deployment` i `kubectl apply --dry-run=server -f k8s/`.
- **Labeli koji se ne poklapaju** između `selector` i `template`. Provjera: `kubectl describe svc <ime>`, redak `Endpoints`.

Zapiši u [`docs/ai-log.md`](ai-log.md) što je AI predložio i što si ispravio.

---

## 9. Zadatak `lab-09`

Na grani `lab-09-…`, kao PR s labelom `lab-09`, u mapi `k8s/` svog repozitorija:

**Kriteriji prihvaćanja:**

- [ ] manifesti za **sve** komponente projekta (aplikacija, baza, cache)
- [ ] aplikacija: Deployment s **barem 2 replike** i Service
- [ ] baza: StatefulSet (ili Deployment) s **PersistentVolumeClaimom**
- [ ] image aplikacije iz GHCR-a s tagom **punog SHA-a**, ne `latest`
- [ ] `readinessProbe` i `livenessProbe` na aplikaciji, `resources.requests` i `limits.memory` na svim kontejnerima
- [ ] konfiguracija u ConfigMapu, lozinke u Secretu; **Secret s lozinkom nije u gitu**
- [ ] `kubectl apply -f k8s/` na čistom clusteru (nakon `make k8s-secret`) digne sve, svi podovi `Running 1/1`
- [ ] u opisu PR-a: izlaz `kubectl get pods`, `curl` na `/health` iznutra iz clustera s **dva različita** `host`, i jedan riješen slučaj iz `k8s/vjezbe/` (STATUS, naredba, redak koji otkriva uzrok)
- [ ] ako si koristio AI, zapis u `docs/ai-log.md`

| Bodovi | Kriterij |
| --- | --- |
| 3 | sve ispunjeno |
| 2 | radi, ali bez proba ili `resources`, ili samo jedna replika |
| 1 | radi samo dio stacka (npr. aplikacija bez baze) |
| 0 | nema manifesta ili ništa ne radi |

**Rok:** početak sljedećeg termina (računa se otvaranje PR-a).

---

## Česte greške

- **`ImagePullBackOff` na vlastitom imageu.** Paket u GHCR-u je privatan. Packages → paket → *Package settings* → *Change visibility* → Public ([7. tjedan](week-07-cd.md)).
- **`CreateContainerConfigError: secret "shortener-db" not found`.** Nisi pokrenuo `make k8s-secret`, ili si ga pokrenuo za drugi namespace.
- **`container has runAsNonRoot and image has non-numeric user`.** Dockerfile ima `USER app`, a Kubernetes ne može provjeriti je li `app` root. U `securityContext` dodaj `runAsUser: 10001` (UID iz Dockerfilea).
- **`CrashLoopBackOff`, u logu `failed to resolve host 'baza'`.** `POSTGRES_HOST` ne odgovara imenu Servicea baze.
- **Service ne radi, `Endpoints` u `kubectl describe svc` je prazan.** `selector` u Serviceu ne odgovara labelima podova, ili nijedan pod nije Ready.
- **Promjena u ConfigMapu nema efekta.** Podovi čitaju varijable samo pri pokretanju: `kubectl rollout restart deploy/api`.
- **Baza je izgubila podatke.** `make cluster-down` briše i diskove. To je očekivano na lokalnom clusteru.
- **`Pending` na laptopu s 8 GB.** Ugasi Compose stack iz 5. tjedna i Ansible servere (`make server-down`); svi se natječu za istu memoriju.
