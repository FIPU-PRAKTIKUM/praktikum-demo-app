# k8s/

**9. tjedan.** Kubernetes manifesti za URL shortener: isti stack kao [`compose.yaml`](../compose.yaml), samo na kind clusteru.

Lekcija s teorijom i zadatkom: [`docs/week-09-kubernetes.md`](../docs/week-09-kubernetes.md).

```bash
make cluster-up                 # iz korijena repozitorija
make k8s-secret                 # Secret shortener-db iz .env (lozinka ne ide u git)
kubectl apply -f k8s/           # samo datoteke u k8s/, ne i k8s/vjezbe/
kubectl rollout status deploy/api --timeout=180s
kubectl get pods                # svi Running 1/1
```

U drugom terminalu (ostaje otvoren):

```bash
kubectl port-forward svc/api 8000:8000
```

U prvom:

```bash
curl localhost:8000/health
```

Čišćenje:

```bash
kubectl delete -f k8s/          # obriši sve (PVC s podacima baze ostaje: kubectl delete pvc data-db-0)
```

## Datoteke

| Datoteka | Što je |
| --- | --- |
| `configmap.yaml` | konfiguracija koja nije tajna: gdje su baza i Redis, ime baze, TTL cachea |
| `db.yaml` | PostgreSQL: StatefulSet s diskom (PVC) i Service `db` |
| `cache.yaml` | Redis: Deployment i Service `cache` |
| `api.yaml` | API: Deployment s 2 replike, probama i resursima, i Service `api` |
| `vjezbe/` | pet namjerno pokvarenih Deploymenta za vježbu debugginga ([lekcija, poglavlje 7](../docs/week-09-kubernetes.md#7-debugging-isti-postupak-kao-u-2-tjednu)) |

Secret `shortener-db` **nije u mapi**: napravi ga `make k8s-secret` iz tvog `.env`. Kao YAML bi lozinka završila u gitu.

---

## `configmap.yaml`

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: shortener-config
data:
  POSTGRES_HOST: db
  POSTGRES_PORT: "5432"
  POSTGRES_DB: app
  REDIS_URL: redis://cache:6379/0
  CACHE_TTL: "3600"
```

- **`apiVersion` i `kind`** su u svakom manifestu: koja vrsta objekta i koja verzija sheme. Isti obrazac kao u [`kind/kind-config.yaml`](../kind/kind-config.yaml).
- **`metadata.name`** je ime po kojem ga drugi objekti traže (`configMapRef: name: shortener-config`).
- **`data`** su parovi ključ–vrijednost. Vrijednosti su uvijek **stringovi**, pa `"5432"` mora u navodnike.
- **`POSTGRES_HOST: db`** je ime Servicea baze. U clusteru svaki Service ima DNS ime, kao što je u Composeu ime servisa bilo ime hosta.

---

## `db.yaml`

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: db
spec:
  serviceName: db
  replicas: 1
  selector:
    matchLabels:
      app: db
  template:
    metadata:
      labels:
        app: db
    spec:
      containers:
        - name: postgres
          image: postgres:16
```

- **StatefulSet**, a ne Deployment: pod ima stalno ime `db-0` i svoj disk koji preživi restart. Deployment je za podove koji su međusobno zamjenjivi i ne čuvaju ništa.
- **`selector.matchLabels`** kaže kojim podovima StatefulSet upravlja, a **`template.metadata.labels`** je label koji novi podovi dobiju. Moraju se poklapati.
- **`template`** je predložak poda: sve ispod njega je isto kao da pišeš Pod.

```yaml
          env:
            - name: POSTGRES_USER
              valueFrom:
                secretKeyRef: { name: shortener-db, key: POSTGRES_USER }
            - name: POSTGRES_PASSWORD
              valueFrom:
                secretKeyRef: { name: shortener-db, key: POSTGRES_PASSWORD }
            - name: POSTGRES_DB
              valueFrom:
                configMapKeyRef: { name: shortener-config, key: POSTGRES_DB }
            - name: PGDATA
              value: /var/lib/postgresql/data/pgdata
```

- **`secretKeyRef`** čita jednu vrijednost iz Secreta, **`configMapKeyRef`** iz ConfigMapa. Postgres image čita iste varijable kao u Composeu.
- **`PGDATA`** u podmapi: Postgres traži praznu mapu, a korijen diska ne mora biti prazan (na nekim clusterima u njemu je `lost+found`).

```yaml
          volumeMounts:
            - name: data
              mountPath: /var/lib/postgresql/data
          readinessProbe:
            exec:
              command: ["sh", "-c", "pg_isready -h 127.0.0.1 -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\""]
            periodSeconds: 5
          resources:
            requests: { cpu: 100m, memory: 128Mi }
            limits: { memory: 512Mi }
  volumeClaimTemplates:
    - metadata:
        name: data
      spec:
        accessModes: ["ReadWriteOnce"]
        resources:
          requests:
            storage: 1Gi
```

- **`readinessProbe` s `exec`** pokreće naredbu u kontejneru, isto kao `healthcheck` u `compose.yaml`. Dok ne prođe, Service `db` ne šalje promet na ovaj pod.
- **`volumeClaimTemplates`** napravi PersistentVolumeClaim za svaki pod: `data-db-0`. Kind ga ispuni diskom na nodeu (StorageClass `standard`). `kubectl get pvc`.
- **`ReadWriteOnce`**: disk može koristiti jedan node odjednom. Za bazu s jednom replikom to je dovoljno.

```yaml
---
apiVersion: v1
kind: Service
metadata:
  name: db
spec:
  selector:
    app: db
  ports:
    - port: 5432
```

- **`---`** odvaja dva objekta u istoj datoteci.
- **Service** daje stalnu adresu `db:5432`. Podovi dolaze i odlaze i dobivaju nove IP adrese, a Service ostaje. Promet šalje podovima s labelom `app: db` koji su Ready.

---

## `cache.yaml`

Redis kao **Deployment** i Service `cache`. Disk ne treba: u cacheu je samo kopija onoga što je u bazi, pa je u redu da nestane. Readiness probe je `redis-cli ping`, isto kao u Composeu.

---

## `api.yaml`

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
spec:
  replicas: 2
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
        - name: api
          image: ghcr.io/fipu-praktikum/praktikum-demo-app:bfa079d4ee815df90c0d91c42c4d1254aefc34b4
          ports:
            - containerPort: 8000
```

- **`replicas: 2`**: Deployment stalno održava dva poda. Obrišeš jedan, digne novi.
- **`image`** je onaj koji je CI objavio u 7. tjednu, s tagom **punog SHA-a commita**. Novi deploy = novi SHA ovdje. Na Macu s M čipom kind sam povuče `arm64` varijantu istog taga.
- **`containerPort`** je informativan: kaže na kojem portu aplikacija sluša.

```yaml
          envFrom:
            - configMapRef:
                name: shortener-config
            - secretRef:
                name: shortener-db
```

**`envFrom`** učita **sve** ključeve iz ConfigMapa i Secreta kao varijable okruženja. Aplikacija ih čita kao i dosad (`os.getenv`), ne zna da je u Kubernetesu.

```yaml
          readinessProbe:
            httpGet:
              path: /health
              port: 8000
            periodSeconds: 5
          livenessProbe:
            httpGet:
              path: /
              port: 8000
            initialDelaySeconds: 10
            periodSeconds: 10
```

- **`readinessProbe`** na `/health`, koji provjerava bazu i Redis. Kad padne, pod se makne iz Servicea, ali se ne restarta.
- **`livenessProbe`** na `/`, koji odgovara dok god proces radi. Kad padne, pod se restarta. **Namjerno nije `/health`**: kad padne baza, restart API-ja ništa ne popravlja.
- **`initialDelaySeconds`**: prvih 10 sekundi se ne provjerava, da aplikacija stigne krenuti.

```yaml
          resources:
            requests: { cpu: 50m, memory: 96Mi }
            limits: { memory: 256Mi }
          securityContext:
            runAsNonRoot: true
            runAsUser: 10001
            allowPrivilegeEscalation: false
```

- **`requests`** je rezervacija: scheduler stavi pod samo na node koji toliko ima slobodno. `50m` = 5 % jedne jezgre.
- **`limits.memory`** je strop: iznad toga kernel ubije proces (`OOMKilled`). CPU limit namjerno nije postavljen.
- **`runAsNonRoot` + `runAsUser: 10001`**: Kubernetes odbije pokrenuti kontejner kao root. UID je onaj iz [`app/Dockerfile`](../app/Dockerfile) (`useradd --uid 10001 app`). Bez `runAsUser` pod javi `CreateContainerConfigError`: Dockerfile kaže `USER app`, a ime se ne može provjeriti, samo broj.
- **`allowPrivilegeEscalation: false`**: proces ne može dobiti više prava nego što ima. Više o tome u 13. tjednu.

Service `api` je isti kao kod baze, na portu 8000, sa selektorom `app: api`. Promet dijeli između oba poda.

---

## `vjezbe/`

| Datoteka | STATUS koji ćeš vidjeti |
| --- | --- |
| `01-pokvaren.yaml` | `ErrImagePull` → `ImagePullBackOff` |
| `02-pokvaren.yaml` | `Error` → `CrashLoopBackOff` |
| `03-pokvaren.yaml` | `Running`, ali READY `0/1` |
| `04-pokvaren.yaml` | `Pending` |
| `05-pokvaren.yaml` | `OOMKilled` → `CrashLoopBackOff` |

Uzrok potraži sam: `kubectl describe pod -l app=01-pokvaren`, `kubectl logs … --previous`. Podovi imaju drugi label, pa ih Service `api` ne vidi i ne smetaju aplikaciji.
