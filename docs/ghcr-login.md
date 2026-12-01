# Prijava u GHCR: `docker login`, pull i push

GitHub Container Registry (`ghcr.io`) je registry u koji tvoj CI objavljuje image (7. tjedan). Ovaj vodič pokazuje kako se **s vlastitog računala** prijaviti u GHCR, povući image i, kad zatreba, ručno ga objaviti.

> **Pipeline se ne prijavljuje ovako.** Job `publish` koristi `GITHUB_TOKEN`, koji GitHub sam napravi za svaki run. Ovaj vodič je za tvoje računalo, ne za `ci.yml`.

---

## Kada uopće treba prijava?

| Što radiš | Treba prijava? | Prava tokena |
| --- | --- | --- |
| `docker pull` **javnog** paketa | ne | — |
| `docker pull` **privatnog** paketa | da | `read:packages` |
| `docker push` s računala (ručna objava) | da | `write:packages` (uključuje i `read:packages`) |
| objava iz GitHub Actionsa | ne, koristi se `GITHUB_TOKEN` | `permissions: packages: write` u `ci.yml` |

Na kolegiju su paketi **javni** (lekcija 7. tjedna, poglavlje 2), pa za `pull` prijava treba samo dok paket još nije prebačen u *Public*.

---

## 1. Prijava

GHCR ne prima lozinku GitHub računa, nego **token**. Odaberi jedan od dva načina.

### Način A: `gh` CLI (preporuka)

`gh` si već postavio za git (3. tjedan). Njegov token samo dobije dodatno pravo:

```bash
gh auth refresh -h github.com -s write:packages     # otvori preglednik i potvrdi
gh auth status                                      # Token scopes: … 'write:packages'
gh auth token | docker login ghcr.io -u <tvoj-github-username> --password-stdin
```

Mora pisati `Login Succeeded`. Za samo `pull` dovoljno je `-s read:packages`.

Radi isto u bashu, zsh-u i PowerShellu.

### Način B: Personal access token (classic)

Ako nemaš `gh` ili radiš na tuđem računalu:

1. GitHub → avatar → **Settings** → **Developer settings** → **Personal access tokens** → **Tokens (classic)** → *Generate new token (classic)*.
2. *Note*: npr. `ghcr-laptop`. *Expiration*: do kraja semestra, ne *No expiration*.
3. Scope: **`write:packages`** (automatski označi i `read:packages`). Ništa više: ne treba ni `repo` ni `delete:packages`.
4. *Generate token* i **odmah ga kopiraj**. GitHub ga više nikad neće prikazati.

> **Fine-grained token ne radi za GHCR.** Za pakete GitHub i dalje traži *classic* token.

Prijava, tako da token ne završi u povijesti shella:

```bash
# bash / zsh: token se upisuje bez prikaza na ekranu
read -rs CR_PAT && echo "$CR_PAT" | docker login ghcr.io -u <tvoj-github-username> --password-stdin
unset CR_PAT
```

```powershell
# PowerShell
$CR_PAT = Read-Host -AsSecureString "Token"
[System.Net.NetworkCredential]::new("", $CR_PAT).Password | docker login ghcr.io -u <tvoj-github-username> --password-stdin
```

**Nikad** `docker login -p <token>`: token ostaje u povijesti shella i vidljiv je u popisu procesa.

### Gdje se prijava sprema

`docker login` zapamti prijavu, pa je ne trebaš ponavljati:

- **macOS i Windows (Docker Desktop):** u Keychainu / Credential Manageru. Sigurno.
- **Linux bez credential helpera:** u `~/.docker/config.json`, samo base64, **praktički čitljivo**. Na tuđem ili dijeljenom računalu (računalni praktikum!) se nakon rada **obavezno odjavi**:

```bash
docker logout ghcr.io
```

---

## 2. Pull

```bash
docker pull ghcr.io/<vlasnik>/<repozitorij>:latest
docker pull ghcr.io/<vlasnik>/<repozitorij>:<puni-sha-commita>
```

- `<vlasnik>` je tvoj username ili organizacija, `<repozitorij>` ime repozitorija. Sve **malim slovima**: `FIPU-PRAKTIKUM` → `fipu-praktikum`.
- Točno ime vidiš na stranici paketa: profil ili organizacija → **Packages** → paket → naredba `docker pull` gore desno.

Pokretanje cijelog stacka s objavljenim imageom: lekcija 7. tjedna, poglavlje 5 (`compose.staging.yaml`).

---

## 3. Ručni push (samo kad zatreba)

Image na `main` objavljuje **CI, ne ti**. Ručni push je za isprobavanje (npr. registry prije nego što je publish job gotov) ili kad pipeline ne radi. Pravila:

- **Ne guraj `:latest` ni SHA tag ručno.** Ta dva taga znače „ovo je prošlo CI na `main`”. Ručni image označi nečim što se odmah vidi, npr. `:dev-<ime>`.
- Image **poveži s repozitorijem** labelom `org.opencontainers.image.source`. Bez nje paket „visi” na profilu, nije vezan uz repozitorij i ne nasljeđuje njegova prava pristupa.

```bash
IMAGE=ghcr.io/<vlasnik>/<repozitorij>
docker build -t $IMAGE:dev-ana \
  --label org.opencontainers.image.source=https://github.com/<vlasnik>/<repozitorij> \
  app
docker push $IMAGE:dev-ana
```

### Mac s Apple Silicon čipom (M1, M2…)

Image izgrađen na M Macu je **samo `linux/arm64`**. Na x86 računalu ili serveru (većina cloud servera i CI runnera) se ne može pokrenuti: `exec format error`, ili `no matching manifest for linux/amd64`. Za objavu koju će koristiti i drugi izgradi obje arhitekture odjednom:

```bash
docker buildx build --platform linux/amd64,linux/arm64 \
  -t $IMAGE:dev-ana \
  --label org.opencontainers.image.source=https://github.com/<vlasnik>/<repozitorij> \
  --push app
```

CI to već radi sam (`platforms` u jobu `publish`, lekcija 7. tjedna, poglavlje 3.6).

### Provjera

```bash
docker buildx imagetools inspect $IMAGE:dev-ana     # tagovi i platforme
```

U pregledniku: **Packages** → paket → tag `dev-ana` je na popisu, a desno piše povezani repozitorij.

---

## 4. Česte greške

| Poruka | Uzrok | Rješenje |
| --- | --- | --- |
| `unauthorized` kod `pull` | paket je privatan, a nisi prijavljen; ili token nema `read:packages` | prijavi se (poglavlje 1) ili prebaci paket u *Public* |
| `denied: permission_denied: write_package` | token nema `write:packages`; ili nemaš pravo pisanja na repozitorij/paket | `gh auth refresh -s write:packages` pa ponovni `docker login`; provjeri da si collaborator s pravom *Write* |
| `denied` kod **prvog** pusha u organizaciju (`ghcr.io/<organizacija>/…`) | organizacija ne dopušta članovima stvaranje paketa | prvi put neka paket napravi CI (merge u `main`); nakon toga push radi |
| `denied` već kod `docker login` | krivi token, istekao token ili je upisana lozinka računa | novi token, ponovni `docker login` |
| `repository name must be lowercase` | u imenu su velika slova | `fipu-praktikum`, ne `FIPU-PRAKTIKUM` |
| `no matching manifest for linux/arm64/v8` | image je samo za amd64, a ti si na M Macu | `platforms` u CI-ju; privremeno `docker pull --platform linux/amd64 …` |
| `exec format error` kod pokretanja | image je izgrađen za drugu arhitekturu | `docker buildx build --platform linux/amd64,linux/arm64 … --push` |
| `Multi-platform build is not supported for the docker driver` | Docker Engine na Linuxu bez buildx buildera | `docker buildx create --use` pa ponovi build |
| WSL: `docker-credential-desktop.exe: executable file not found` | `~/.docker/config.json` u WSL-u traži helper iz Windowsa | iz `config.json` obriši red `"credsStore": …` i ponovi `docker login` |
| prijava je „nestala” nakon `docker login` za drugi račun | po registryju se pamti **jedna** prijava | `docker logout ghcr.io` pa prijava s računom koji treba |

---

## Sažetak

```bash
gh auth refresh -h github.com -s write:packages
gh auth token | docker login ghcr.io -u <username> --password-stdin
docker pull ghcr.io/<vlasnik>/<repozitorij>:latest
docker logout ghcr.io                                # na tuđem računalu
```
