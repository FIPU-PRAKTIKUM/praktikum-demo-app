# 10. tjedan — Kubernetes II: Helm, Ingress i GitOps s Argo CD-om

Prošli tjedan aplikacija je radila na clusteru, ali tri stvari su još bile ručne. Manifesti su imali tvrdo upisane vrijednosti, pa bi za produkciju trebala druga kopija svih datoteka. Aplikacija je bila dostupna samo preko `port-forward`. I svaki deploy je bio netko tko pokrene `kubectl apply`. Ovaj tjedan rješavamo sve tri: **Helm** pretvara manifeste u predložak s vrijednostima, **Ingress** otvara aplikaciju na `http://localhost`, a **Argo CD** sam deploya ono što je u gitu. Nitko više ne pokreće `kubectl apply`.

Na kraju ovog tjedna trebao bi znati:

- objasniti što su chart, template, values i release, i napraviti chart iz manifesta,
- instalirati, nadograditi i vratiti release (`install`, `upgrade`, `rollback`),
- objasniti razliku između Ingressa i ingress controllera,
- objasniti GitOps i razliku između **push** i **pull** deploya,
- postaviti Argo CD `Application` i pokazati da commit mijenja cluster i da se ručna izmjena vraća.

---

## 1. Helm

> Naredbe možeš kopirati cijeli blok odjednom. Ako ti zsh na macOS-u javi `command not found: #`, jednom pokreni `setopt interactivecomments` (komentari iza `#`).

U `k8s/` su isti podaci ponovljeni na više mjesta (ime `api`, tag imagea), a za produkciju s 3 replike i većim diskom trebala bi druga kopija svih datoteka. Helm odvaja **strukturu** (template) od **brojki** (values).

| Pojam | Što je |
| --- | --- |
| **chart** | mapa s templateovima i zadanim vrijednostima: [`helm/shortener/`](../helm/shortener/) |
| **template** | manifest s rupama: `replicas: {{ .Values.api.replicaCount }}` |
| **values** | vrijednosti za rupe: `values.yaml` (zadano) i `values-dev.yaml` / `values-prod.yaml` (razlike po okruženju) |
| **release** | jedna instalacija charta na clusteru, s imenom i poviješću verzija |

```text
templates/*.yaml  +  values.yaml  +  values-dev.yaml   ──helm──►   običan YAML   ──►   cluster
                                     (nadjačava)
```

Helm ne radi ništa magično: na kraju je isti YAML kao u `k8s/`. To se vidi bez clustera:

```bash
helm lint helm/shortener
helm template shortener helm/shortener -f helm/shortener/values-dev.yaml     # ispiše gotov YAML
helm template shortener helm/shortener -f helm/shortener/values-prod.yaml | grep replicas
```

Isti chart, dvije datoteke s vrijednostima, dvije različite instalacije. Objašnjenje charta datoteku po datoteku: [`helm/README.md`](../helm/README.md).

### Release: install, upgrade, rollback

```bash
make k8s-secret NS=helmtest              # Secret za bazu u namespaceu helmtest
helm install shortener helm/shortener -n helmtest -f helm/shortener/values-dev.yaml --set ingress.enabled=false
helm list -n helmtest
helm upgrade shortener helm/shortener -n helmtest -f helm/shortener/values-dev.yaml --set ingress.enabled=false --set api.replicaCount=3
helm history shortener -n helmtest       # revizija 1, revizija 2
helm rollback shortener 1 -n helmtest    # natrag na 2 replike
helm uninstall shortener -n helmtest
kubectl delete namespace helmtest
```

`ingress.enabled=false` zato da se ova proba ne sudari s aplikacijom koju kasnije deploya Argo CD: oba Ingressa bez `host` vrijedila bi za `http://localhost`.

`--set` je zgodan za probu, ali ostaje samo na clusteru. Ono što treba vrijediti piše se u values datoteku i commita.

---

## 2. Ingress

**Ingress** je pravilo „HTTP zahtjev za ovaj host i putanju šalji ovom Serviceu”. Sam Ingress ne radi ništa: treba ga netko čitati i stvarno primati promet. To je **ingress controller**, običan pod s reverse proxyjem.

```text
browser ──► localhost:80 ──► kind node:80 ──► Traefik (ingress controller) ──► Service shortener-api ──► podovi
            (kind-config.yaml: extraPortMappings)   čita Ingress objekte
```

Mi koristimo **Traefik**. Na kind clusteru sluša na portu 80 samog nodea (`hostPort`), a [`kind/kind-config.yaml`](../kind/kind-config.yaml) od 1. tjedna prosljeđuje port 80 nodea na tvoje računalo. Zato aplikacija radi na `http://localhost`, bez `port-forward`. Postavke su u [`kind/traefik-values.yaml`](../kind/traefik-values.yaml).

```bash
make ingress-up                          # Traefik u namespaceu traefik
kubectl get ingressclass                 # traefik (default)
```

Ingress u chartu ([`templates/ingress.yaml`](../helm/shortener/templates/ingress.yaml)):

```yaml
spec:
  ingressClassName: traefik
  rules:
    - http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: shortener-api
                port:
                  number: 8000
```

Bez `host` pravilo vrijedi za svaki host, pa i za `localhost`. U produkciji tu ide pravo ime, npr. `shortener.example.com` (vidi `values-prod.yaml`).

> Stariji tutoriali koriste **ingress-nginx**. Taj projekt se više ne održava, pa ga ne koristimo. Ingress objekt je isti za oba; mijenja se samo `ingressClassName`. Nasljednik Ingressa je **Gateway API**, koji ćeš sresti u novijim projektima.

---

## 3. GitOps

Dosad je deploy bio **push**: netko (ti ili CI) s pristupom clusteru pokrene `kubectl apply` ili `helm upgrade`. GitOps okreće smjer:

| | Push (dosad) | Pull (GitOps) |
| --- | --- | --- |
| tko deploya | čovjek ili CI pipeline | agent **u clusteru** (Argo CD) |
| odakle | s laptopa ili CI runnera | iz **gita** |
| tko treba pristup clusteru | svatko tko deploya, i CI | samo agent; CI ne treba nikakve ključeve clustera |
| ručna izmjena na clusteru | ostaje dok je netko ne primijeti | agent je primijeti i **vrati** |
| što je pokrenuto | treba pitati cluster | piše u gitu, s poviješću i autorom |
| rollback | ponovno pokreni stari deploy | `git revert` |

Četiri pravila GitOpsa: stanje je **deklarativno** (YAML), spremljeno u **git** (verzije, review), **povlači** ga agent sam, i agent ga **stalno usklađuje**. Ista ideja kao reconcile petlja u Kubernetesu iz 9. tjedna, samo što je „željeno stanje” sad commit u gitu.

---

## 4. Argo CD

```bash
make argocd-up                           # Argo CD u namespaceu argocd; na kraju ispiše admin lozinku
```

Sučelje, u drugom terminalu (ostaje otvoren):

```bash
make argocd-ui                           # http://localhost:8080, korisnik admin, lozinka: make argocd-password
```

Sučelje je prazno dok ne primijeniš `Application` (sljedeće poglavlje).

Argo CD je skup podova u clusteru. Najvažniji je **application controller**, koji svake minute usporedi git s clusterom. Postavke za laptop su u [`argocd/argocd-values.yaml`](../argocd/argocd-values.yaml).

### Application

Sve što Argo CD treba znati je u jednom objektu, [`argocd/application.yaml`](../argocd/application.yaml):

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: shortener
  namespace: argocd
spec:
  project: default
  source:                                # ŠTO
    repoURL: https://github.com/FIPU-PRAKTIKUM/praktikum-demo-app.git
    targetRevision: main
    path: helm/shortener
    helm:
      valueFiles: [values-dev.yaml]
  destination:                           # GDJE
    server: https://kubernetes.default.svc
    namespace: shortener
  syncPolicy:                            # KAKO
    automated:
      prune: true
      selfHeal: true
    syncOptions: [CreateNamespace=true]
```

| Polje | Značenje |
| --- | --- |
| `source` | repo, grana i mapa s chartom; Argo CD sam pokrene `helm template` s navedenim values |
| `destination` | `kubernetes.default.svc` je cluster u kojem Argo CD radi; namespace u koji ide aplikacija |
| `automated` | sync bez klika čim se git promijeni |
| `prune` | obriši iz clustera ono što je obrisano iz gita |
| `selfHeal` | ručnu izmjenu na clusteru vrati na stanje iz gita |
| `CreateNamespace` | napravi namespace `shortener` ako ne postoji |

```bash
make k8s-secret NS=shortener             # lozinka baze; Argo CD je ne može dobiti iz gita
kubectl apply -f argocd/application.yaml
kubectl -n argocd wait application/shortener --for=jsonpath='{.status.health.status}'=Healthy --timeout=300s
kubectl -n argocd get applications       # SYNC STATUS: Synced, HEALTH STATUS: Healthy
curl localhost/health
```

Sve to odjednom radi i `make argocd-app`.

U UI-ju klikni aplikaciju: vidi se stablo svih objekata (Deployment → ReplicaSet → Pod) i njihovo stanje.

| Stanje | Značenje |
| --- | --- |
| **Synced** / **OutOfSync** | je li cluster isti kao git |
| **Healthy** / **Progressing** / **Degraded** | rade li objekti (podovi Ready, rollout gotov) |

### GitOps petlja: commit → cluster

1. Promijeni `api.replicaCount` u `helm/shortener/values-dev.yaml` s 2 na 3.
2. Commit i push na `main` (kroz PR, kao i sve ostalo).
3. Argo CD unutar minute primijeti novi commit (ili klikni **Refresh**), napravi sync i digne treći pod.

Nitko nije pokrenuo `kubectl`. U gitu piše tko je, kada i zašto promijenio broj replika.

### Drift: ručna izmjena

```bash
kubectl -n shortener scale deploy/shortener-api --replicas=1
sleep 15
kubectl -n shortener get deploy shortener-api    # opet onoliko koliko piše u gitu
```

Argo CD je vidio razliku (OutOfSync) i, zbog `selfHeal: true`, vratio stanje iz gita. Isto kao Ansible u 8. tjednu, samo bez da itko išta pokrene.

### Novi image = novi commit

Argo CD prati **git, ne registry**. Kad CI objavi novi image u GHCR, na clusteru se ništa ne dogodi dok netko ne promijeni tag u `values-dev.yaml`:

```yaml
api:
  image:
    tag: <novi-sha>                      # SHA s kojeg je CI objavio image
```

Commit, push, Argo CD deploya. Rollback je `git revert` tog commita. U većim timovima taj korak radi CI sam (zadnji korak pipelinea otvori PR s novim tagom) ili Argo CD Image Updater.

### Privatni repozitorij

Tvoj repozitorij je privatan, pa ga Argo CD ne može čitati bez prijave. Napravi **fine-grained personal access token** na GitHubu: *Settings → Developer settings → Fine-grained tokens*, samo tvoj repozitorij, samo **Contents: Read-only**. Zatim:

```bash
kubectl -n argocd create secret generic repo-praktikum \
  --from-literal=type=git \
  --from-literal=url=https://github.com/<korisnik>/<repo>.git \
  --from-literal=username=<korisnik> \
  --from-literal=password=<token>
kubectl -n argocd label secret repo-praktikum argocd.argoproj.io/secret-type=repository
```

Token ide samo u cluster, **nikad u git**. U `argocd/application.yaml` promijeni `repoURL` na svoj repozitorij.

---

## 5. Redoslijed od nule

```bash
make cluster-up
make ingress-up
make argocd-up
make argocd-app                          # Secret + Application, čeka dok aplikacija ne odgovori
curl localhost/health
```

Ako ti treba RAM: `kubectl delete -f k8s/` (stack iz 9. tjedna), `make server-down`, ugasi Compose.

---

## 6. AI kutak

- **Lozinke u `values.yaml`.** Argo CD čita git, pa sve u values završi u gitu. Lozinka ide u Secret izvan gita (`existingSecret`).
- **`image.tag: latest`** u values. Argo CD ne vidi promjenu jer se git nije promijenio, a ne zna se što je pokrenuto.
- **Chart iz `helm create` s puno nepotrebnih datoteka** (`hpa.yaml`, `serviceaccount.yaml`, testovi). Obriši što ne koristiš i razumij što ostaje.
- **Anotacije za ingress-nginx** (`nginx.ingress.kubernetes.io/...`) na Traefiku ne rade ništa.
- **`argocd` CLI naredbe s `--insecure` i admin lozinkom u skripti** koja ide u git.
- Provjera: `helm lint`, `helm template … | kubectl apply --dry-run=server -f -`.

Zapiši u [`docs/ai-log.md`](ai-log.md) što je AI predložio i što si ispravio.

---

## 7. Zadatak `lab-10`

Na grani `lab-10-…`, kao PR s labelom `lab-10`, u svom repozitoriju:

**Kriteriji prihvaćanja:**

- [ ] Helm chart u `helm/<ime>/`, nastao iz manifesta iz `lab-09`
- [ ] `values.yaml` i barem **dvije** datoteke okruženja (`values-dev.yaml`, `values-prod.yaml`) s vidljivom razlikom (replike, resursi, disk)
- [ ] `helm lint` prolazi i `helm template` renderira bez greške
- [ ] Ingress: aplikacija odgovara na `http://localhost` (`make ingress-up`)
- [ ] lozinke **nisu** u values ni bilo gdje u gitu (`existingSecret`)
- [ ] `argocd/application.yaml` pokazuje na tvoj repozitorij, `automated` s `prune` i `selfHeal`
- [ ] u opisu PR-a: screenshot Argo CD UI-ja (**Synced** i **Healthy**), link na commit koji mijenja values i dokaz da je cluster slijedio (npr. `kubectl get pods` prije i poslije), i dokaz da se ručni `kubectl scale` vratio
- [ ] ako si koristio AI, zapis u `docs/ai-log.md`

| Bodovi | Kriterij |
| --- | --- |
| 3 | sve ispunjeno, GitOps petlja i drift dokazani |
| 2 | chart i Argo CD rade, ali nema dokaza da commit mijenja cluster |
| 1 | samo Helm chart, bez Argo CD-a |
| 0 | nema charta |

**Rok:** početak sljedećeg termina (računa se otvaranje PR-a).

---

## Česte greške

- **Argo CD: `repository not found` / `authentication required`.** Repozitorij je privatan, a repo Secret ne postoji, nema labela `argocd.argoproj.io/secret-type=repository`, ili token nema pristup tom repozitoriju.
- **Argo CD: `app path does not exist`.** `path` ili `targetRevision` ne odgovaraju gitu. Promjena mora biti **pushana** na tu granu: Argo CD ne vidi tvoje lokalne datoteke.
- **Podovi u `CreateContainerConfigError`, `secret "shortener-db" not found`.** Secret je u drugom namespaceu. `make k8s-secret NS=shortener`.
- **`curl localhost` javlja `404 page not found`.** To je Traefik: radi, ali nijedan Ingress ne odgovara. Provjeri `kubectl get ingress -A` i `ingressClassName`.
- **`curl localhost` javlja `no available server`.** Ingress postoji, ali iza Servicea nema Ready podova. `kubectl -n shortener get pods`.
- **`Connection refused` na `localhost:80`.** Traefik nije instaliran (`make ingress-up`) ili cluster nije napravljen s `kind/kind-config.yaml`.
- **Promijenio si values, a ništa se ne događa.** Nisi pushao, ili si promijenio `values.yaml` a Argo CD koristi `values-dev.yaml` koji tu vrijednost nadjačava. Klikni **Refresh** u UI-ju.
- **`helm upgrade` javlja `another operation is in progress`.** Prethodni `helm install` je prekinut. `helm history`, pa `helm rollback` na zadnju uspješnu reviziju.
- **Isti chart i u Helmu i u Argo CD-u.** Ako si chart instalirao ručno (`helm install`) u isti namespace, Argo CD i Helm se svađaju oko istih objekata. Ručni release obriši: `helm uninstall`.
