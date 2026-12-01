# 7. tjedan — Continuous Delivery

U 6. tjednu CI je na svaki PR provjerio da se image **može** buildati, a onda ga bacio. Ovaj tjedan pipeline ide korak dalje: kad se PR mergea u `main`, isti image se objavi u **registry** (GitHub Container Registry, GHCR), označen commitom iz kojeg je nastao. Taj image je **artefakt**: nepromjenjiv paket koji se odsad deploya na svako okruženje. Isti image u 10. tjednu pokreće Kubernetes, a u 11. ga Argo CD sam povlači.

Ovo je i tjedan **prve kontrolne točke** (`checkpoint-1`).

Na kraju ovog tjedna trebao bi znati:

- objasniti razliku između continuous integration, delivery i deploymenta,
- objasniti zašto se deploya **artefakt**, a ne kod, i zašto se isti image seli kroz okruženja,
- dodati job koji na merge u `main` objavi image u GHCR, s pravima `permissions` i uvjetom `if`,
- označiti image git SHA-om i provjeriti koja je verzija pokrenuta,
- pokrenuti objavljeni image lokalno kao „staging”,
- postaviti tag `checkpoint-1`.

---

## 1. CI, CD i CD

| Pojam | Što znači | Kod nas |
| --- | --- | --- |
| **Continuous Integration** | svaka promjena se automatski provjeri prije mergea | 6. tjedan: lint, testovi, build na PR-u |
| **Continuous Delivery** | svaka promjena na `main` automatski postaje **artefakt spreman za deploy**; deploy u produkciju je jedan klik ili jedan commit | ovaj tjedan: image u GHCR na svaki merge |
| **Continuous Deployment** | isto, ali u produkciju ide i bez klika, ako svi koraci prođu | 11. tjedan: Argo CD sam sinkronizira cluster |

Razlika između zadnja dva retka je samo u tome **tko pritisne gumb** za produkciju. Sve prije toga je isto.

### Artefakt, ne kod

Na produkciju se ne šalje kod koji se tamo ponovno builda, nego **točno onaj image** koji je prošao testove. Image je nepromjenjiv: `ghcr.io/…/praktikum-demo-app:3f9c2e1…` danas i za godinu dana sadrži iste bajtove.

```text
commit 3f9c2e1 ─► CI: test ✓ build ✓ ─► image :3f9c2e1 ─► staging ─► production
                                                            (isti image, druga konfiguracija)
```

Razlike između okruženja (adresa baze, lozinke, broj replika) **nisu u imageu**, nego u konfiguraciji koja se preda pri pokretanju: varijable okruženja, `.env`, kasnije ConfigMap i Secret. Tako ono što si testirao na stagingu je bajt po bajt ono što ide u produkciju. Princip je iz [12-factor app](https://12factor.net/config): *config u okruženju, ne u kodu*.

### Okruženja i strategije deploya

Predavanje je pokrilo načine kako novi image zamijeniti stari bez prekida. Ukratko:

| Strategija | Kako | Kada |
| --- | --- | --- |
| **recreate** | ugasi staro, digni novo | najjednostavnije; kratak prekid |
| **rolling** | zamijeni instance jednu po jednu | zadano u Kubernetesu (10. tjedan) |
| **blue-green** | digni cijelu novu verziju uz staru, pa prebaci promet odjednom | brz povratak: samo vratiš promet |
| **canary** | novu verziju dobije mali postotak korisnika, pa sve više | rizične promjene; treba dobar monitoring (12. tjedan) |
| **feature flag** | novi kod je deployan, ali **isključen** dok ga ne uključiš u konfiguraciji | odvaja deploy od puštanja funkcionalnosti |

Svima je zajedničko isto: **nepromjenjiv image s jasnom verzijom**. Bez toga se ne zna ni što vratiti ni na što.

---

## 2. GHCR: registry uz repozitorij

**GitHub Container Registry** (`ghcr.io`) je registry za Docker imagee ugrađen u GitHub. Image se zove po repozitoriju:

```text
ghcr.io / fipu-praktikum / praktikum-demo-app : 3f9c2e1d…
registry   vlasnik         ime repozitorija    tag
```

- Ime imagea mora biti **malim slovima**. `docker/metadata-action` to radi sam, pa `FIPU-PRAKTIKUM` postane `fipu-praktikum`.
- Pipeline se prijavljuje s **`GITHUB_TOKEN`**: GitHub ga sam napravi za svaki run i obriše nakon njega. Ne treba vlastiti token ni secret.
- Paket se vidi na profilu vlasnika (ili organizacije) pod **Packages** i povezan je s repozitorijem.

### Javni paket, privatni kod

Image iz privatnog repozitorija je po defaultu **privatan paket**. Na kolegiju ga **učini javnim**, jer ga u 10. i 11. tjednu povlače kind cluster i Argo CD, a javni image ne traži prijavu:

*Packages* → tvoj paket → *Package settings* → *Danger Zone* → **Change visibility** → *Public*.

Kod ostaje privatan, javan je samo image. Zato **u imageu ne smije biti tajni**. `.env` ionako ne ulazi u image (`.dockerignore` i `COPY` samo `main.py` iz 4. tjedna), a lozinke se predaju pri pokretanju.

---

## 3. Job `publish` linija po liniju

Gotov workflow je u [`.github/workflows/ci.yml`](../.github/workflows/ci.yml). Jobovi `test` i `build` ostaju isti kao u 6. tjednu. Dodaju se `permissions` na vrhu i novi job:

```yaml
permissions:
  contents: read

jobs:
  # test i build kao u 6. tjednu ...

  publish:
    needs: build
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write
    steps:
      - uses: actions/checkout@v7
      - uses: docker/setup-qemu-action@v4
      - uses: docker/setup-buildx-action@v4

      - name: Login to GHCR
        uses: docker/login-action@v4
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      - name: Image tags
        id: meta
        uses: docker/metadata-action@v6
        with:
          images: ghcr.io/${{ github.repository }}
          tags: |
            type=sha,prefix=,format=long
            type=raw,value=latest

      - name: Build and push
        uses: docker/build-push-action@v7
        with:
          context: ./app
          platforms: linux/amd64,linux/arm64
          push: true
          tags: ${{ steps.meta.outputs.tags }}
          labels: ${{ steps.meta.outputs.labels }}
          build-args: APP_VERSION=${{ github.sha }}
          cache-from: type=gha
```

### 3.1 `permissions`: najmanje što treba

`GITHUB_TOKEN` ima prava koja mu workflow dopusti. **`permissions` na vrhu** vrijedi za sve jobove: `contents: read` znači da token smije samo čitati kod. Job `publish` traži jedno pravo više, **`packages: write`**, da smije pisati u GHCR. Bez toga push padne s `denied: installation not allowed to Write organization package` ili sličnom porukom.

To je načelo **najmanjih ovlasti** (*least privilege*, 13. tjedan): `test` i `build` izvršavaju kod iz PR-a, pa ne trebaju moći ništa objaviti.

### 3.2 `if`: samo na `main`, nikad na PR-u

```yaml
if: github.event_name == 'push' && github.ref == 'refs/heads/main'
```

Workflow se pokreće na PR **i** na push u `main` (6. tjedan). Bez `if` bi svaki PR objavio image s nepregledanim kodom, a `latest` bi pokazivao na nešto što nikad nije mergeano. Na PR-u se `publish` prikaže kao **skipped**, i to je ispravno.

`needs: build` znači da se objavljuje tek nakon što test i build prođu. Lanac je sad `test → build → publish`.

### 3.3 Tagovi: SHA i `latest`

`docker/metadata-action` od konteksta runa složi popis tagova:

| Pravilo | Rezultat | Čemu služi |
| --- | --- | --- |
| `type=sha,prefix=,format=long` | `:3f9c2e1d…` (puni SHA commita) | **nepromjenjiv**: točno zna iz kojeg je commita; ovaj tag se deploya |
| `type=raw,value=latest` | `:latest` | pomični pokazivač na zadnji merge; zgodno za brzi `docker pull`, **nikad** za produkciju |

`latest` se mijenja na svaki merge, pa ne kaže što je pokrenuto. Kubernetes i Argo CD zato kasnije koriste SHA tag. `labels` dodaje standardne OCI oznake (izvorni repozitorij, commit, datum), pa GHCR zna povezati paket s repozitorijem.

### 3.4 Verzija u aplikaciji

```yaml
build-args: APP_VERSION=${{ github.sha }}
```

U [`Dockerfileu`](../app/Dockerfile) (4. tjedan) `ARG APP_VERSION` postaje `ENV APP_VERSION`, a [`main.py`](../app/main.py) ga vraća na `GET /`. Tag imagea i verzija koju aplikacija javlja su **isti SHA**. Kad nešto pukne, `curl /` kaže koji je commit pokrenut, a `git show <sha>` što je u njemu.

### 3.5 Cache

`cache-from: type=gha` čita slojeve koje je job `build` upravo spremio (`cache-to` u 6. tjednu). Za `linux/amd64` `publish` zato ne builda ništa ispočetka, nego samo složi image iz cachea. Dio za `linux/arm64` (3.6) se builda pod emulacijom, pa job traje minutu-dvije.

### 3.6 Dvije arhitekture: `platforms`

GitHub runner je x86 (`linux/amd64`). Image izgrađen samo za njega na Macu s Apple Silicon čipom (M1, M2…, arhitektura `linux/arm64`) ne prolazi:

```text
no matching manifest for linux/arm64/v8 in the manifest list entries
```

```yaml
- uses: docker/setup-qemu-action@v4          # QEMU: runner može izvršavati arm64 naredbe
...
platforms: linux/amd64,linux/arm64           # jedan tag, dvije varijante imagea
```

Pod istim tagom se objavi **manifest list**: popis varijanti po arhitekturi. `docker pull` sam odabere onu koja odgovara računalu. Provjera:

```bash
docker buildx imagetools inspect ghcr.io/fipu-praktikum/praktikum-demo-app:latest   # Platform: linux/amd64, linux/arm64
```

Bez toga na Macu radi samo `docker pull --platform linux/amd64 …` (emulacija, sporije). Kind cluster u 10. tjednu na Macu također povlači arm64 varijantu.

---

## 4. Merge i provjera

Nakon mergea PR-a koji uvodi `publish`:

1. **Actions** → run na `main`: `test ✓ → build ✓ → publish ✓`.
2. Profil ili organizacija → **Packages** → `praktikum-demo-app`: vidljiva oba taga.
3. Prvi put: promijeni vidljivost u **Public** (poglavlje 2).

```bash
docker pull ghcr.io/fipu-praktikum/praktikum-demo-app:latest
docker image inspect ghcr.io/fipu-praktikum/praktikum-demo-app:latest \
  --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}'   # SHA commita
git log -1 --format=%H origin/main                                            # mora biti isti
```

Za privatni paket `docker pull` traži prijavu: `gh auth token | docker login ghcr.io -u <user> --password-stdin`. Token treba scope `read:packages` (`gh auth refresh -s read:packages`). Sve o prijavi, ručnom pushu i greškama: [vodič za GHCR](ghcr-login.md).

---

## 5. Staging lokalno: pokreni ono što je objavljeno

**Staging** je okruženje što sličnije produkciji, na kojem se nova verzija provjeri prije puštanja korisnicima. Pravi staging dobivamo u 10. i 11. tjednu na Kubernetesu. Dotad ulogu stagingu igra lokalni Compose, ali s jednom važnom razlikom: API se **ne builda iz tvog koda**, nego se povlači **objavljeni image**.

[`compose.staging.yaml`](../compose.staging.yaml) nadjača samo servis `api`:

```yaml
services:
  api:
    build: !reset null
    image: ${API_IMAGE:-ghcr.io/fipu-praktikum/praktikum-demo-app}:${API_TAG:-latest}
    pull_policy: always
```

- **Dvije datoteke s `-f`** spajaju se redom: druga nadjačava prvu. Baza, cache, volumen i `.env` ostaju iz `compose.yaml`.
- **`build: !reset null`** briše `build` iz prve datoteke, pa Compose ne može slučajno buildati lokalni kod.
- **`pull_policy: always`** prije pokretanja uvijek provjeri registry.
- **`API_TAG`** bira verziju. Bez njega je `latest`.

```bash
docker compose -f compose.yaml -f compose.staging.yaml up -d --wait
curl -s localhost:8000/                     # "version": "<SHA zadnjeg mergea>"

# povratak na prethodnu verziju (rollback) = drugi tag, ništa se ne builda
API_TAG=<stariji-sha> docker compose -f compose.yaml -f compose.staging.yaml up -d --wait
curl -s localhost:8000/                     # "version": "<stariji-sha>"
```

Rollback je ovdje **jedna promjena taga**. To je cijela poanta nepromjenjivih artefakata, i isto će raditi Argo CD u 11. tjednu.

---

## 6. Kontrolna točka 1

`checkpoint-1` je **git tag** na tvom repozitoriju. Ocjenjuje se stanje koda u commitu na koji tag pokazuje, u trenutku roka.

Prije taga prođi checklistu iz README-a svog repozitorija (10 bodova, −2 po stavci koja nedostaje):

- [ ] aplikacija s tri komponente: API + baza + Redis, `/health` provjerava obje veze
- [ ] multi-stage `Dockerfile`, image manji od 300 MB
- [ ] `docker compose up` diže cijeli stack
- [ ] CI: lint, testovi i build imagea na svaki PR
- [ ] push imagea u GHCR na merge u `main`
- [ ] branch protection na `main` (obavezan PR, zeleni CI)

```bash
git switch main && git pull                 # tag ide na main, nakon mergea lab-07
git tag checkpoint-1
git push origin checkpoint-1
git ls-remote --tags origin | grep checkpoint-1
```

Tag se ne pomiče sam. Ako nakon taga nešto popraviš, a rok još traje, vidi [šalabahter, poglavlje 6](git-cheatsheet.md#6-tagovi-i-checkpointi).

---

## 7. AI kutak

AI zna napisati publish job za nekoliko sekundi, ali najčešće s ovim greškama. Prođi ih prije commita:

- **Stare verzije akcija** (`login-action@v3`, `metadata-action@v5`, `build-push-action@v5`). Usporedi s *Releases* stranicom.
- **Nema `permissions`** ili je `permissions: write-all`. Treba samo `packages: write`, i to samo na jobu koji objavljuje.
- **Nema `if`**, pa se image objavljuje i s PR-ova.
- **Osobni token (PAT) u secretu** umjesto `GITHUB_TOKEN`-a. Nepotrebno, a PAT obično ima puno veća prava i ne istječe sam.
- **Samo `latest`**, bez SHA taga. Tada se ne zna što je pokrenuto.

Zapiši u [`docs/ai-log.md`](ai-log.md) što je AI predložio i što si ispravio.

---

## 8. Zadatak `lab-07`

Na grani `lab-07-…`, kao PR s labelom `lab-07`:

**Kriteriji prihvaćanja:**

- [ ] job `publish` u `ci.yml`: `needs: build`, `if` samo za push na `main`, `permissions: packages: write`
- [ ] tagovi: puni git SHA i `latest`
- [ ] `APP_VERSION` (ili ekvivalent u tvom jeziku) dobiva `${{ github.sha }}`, a aplikacija ga javlja na nekom endpointu
- [ ] na PR-u `lab-07` je `publish` **skipped**, a nakon mergea **zelen**
- [ ] paket u GHCR-u je **javan**
- [ ] u opisu PR-a (ili komentaru nakon mergea): izlaz `docker pull` i `curl` koji pokazuje da je verzija = SHA zadnjeg commita na `main`
- [ ] tag `checkpoint-1` postavljen na `main`
- [ ] ako si koristio AI, zapis u `docs/ai-log.md`

| Bodovi | Kriterij |
| --- | --- |
| 3 | publish samo na `main`, SHA + `latest`, verzija u aplikaciji = SHA, paket javan |
| 2 | image se objavljuje, ali i s PR-a **ili** bez SHA taga |
| 1 | workflow postoji, ali push u GHCR ne prolazi |
| 0 | nema publish joba |

**Rok:** početak sljedećeg termina (računa se otvaranje PR-a). Za `checkpoint-1` vrijedi rok objavljen na e-učenju.

---

## Česte greške

- **`denied: permission_denied: write_package`** ili `installation not allowed`. Fali `packages: write` na jobu. Na repozitoriju u organizaciji provjeri i *Settings → Actions → General → Workflow permissions*.
- **`repository name must be lowercase`.** Ime imagea je složeno ručno iz `github.repository` u kojem su velika slova. Koristi `metadata-action` ili `${GITHUB_REPOSITORY,,}` u bashu.
- **`publish` se ne pokreće ni nakon mergea.** `if` uspoređuje s `refs/heads/master`, ili `on: push` nema `branches: [main]`.
- **Image je objavljen, ali `version` je `dev`.** `build-args` nije postavljen u jobu `publish` (nego samo u `build`), ili Dockerfile nema `ARG` → `ENV`.
- **`docker pull` traži prijavu** (`unauthorized`). Paket je još privatan. Promijeni vidljivost ili se prijavi (poglavlje 4, [vodič za GHCR](ghcr-login.md)).
- **`no matching manifest for linux/arm64/v8`** na Macu s M čipom. Image je izgrađen samo za `linux/amd64`. Dodaj `setup-qemu-action` i `platforms` (3.6), ili privremeno `docker pull --platform linux/amd64 …`.
- **`manifest unknown`** za `API_TAG=<sha>`. Tag je kratki SHA (7 znakova), a objavljen je puni. Koristi `git rev-parse <kratki>` za puni.
- **Tag `checkpoint-1` je na krivoj grani** ili samo lokalno. `git push origin checkpoint-1` i provjeri s `git ls-remote --tags origin`.
- **Lozinka u imageu.** `COPY . .` u Dockerfileu je kopirao `.env`. Image je sad javan, pa je lozinka javna: promijeni je i popravi `.dockerignore`.
