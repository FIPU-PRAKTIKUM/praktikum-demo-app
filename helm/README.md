# helm/

**10. tjedan.** Helm chart `shortener`: manifesti iz [`k8s/`](../k8s/) pretvoreni u predložak s vrijednostima, plus Ingress.

Lekcija s teorijom i zadatkom: [`docs/week-10-helm-argocd.md`](../docs/week-10-helm-argocd.md).

```bash
helm lint helm/shortener
helm template shortener helm/shortener -f helm/shortener/values-dev.yaml   # gotov YAML, bez clustera

make ingress-up                                  # jednom: Traefik na http://localhost
make k8s-secret NS=helmtest
helm install shortener helm/shortener -n helmtest -f helm/shortener/values-dev.yaml --wait
curl localhost/health
helm uninstall shortener -n helmtest
```

Na kolegiju chart u pravilu instalira **Argo CD** iz gita ([`argocd/`](../argocd/README.md)), a `helm install` je za probu.

## Datoteke

| Datoteka | Što je |
| --- | --- |
| `shortener/Chart.yaml` | ime i verzija charta |
| `shortener/values.yaml` | zadane vrijednosti: replike, image, resursi, disk, ingress |
| `shortener/values-dev.yaml` | lokalni kind cluster; **ovu datoteku koristi Argo CD** |
| `shortener/values-prod.yaml` | primjer produkcije: 3 replike, više resursa, 10 GiB, pravi host |
| `shortener/templates/_helpers.tpl` | zajednički labeli za sve objekte |
| `shortener/templates/configmap.yaml` | ConfigMap; adrese baze i Redisa složene iz imena releasea |
| `shortener/templates/api.yaml` | Deployment i Service API-ja |
| `shortener/templates/db.yaml` | StatefulSet s PVC-om i Service baze |
| `shortener/templates/cache.yaml` | Deployment i Service Redisa |
| `shortener/templates/ingress.yaml` | Ingress za Traefik; samo ako je `ingress.enabled` |
| `shortener/templates/NOTES.txt` | poruka koju Helm ispiše nakon instalacije |

---

## Iz manifesta u template

Isti redak iz [`k8s/api.yaml`](../k8s/api.yaml) i iz charta:

```yaml
# k8s/api.yaml
  name: api
  replicas: 2
  image: ghcr.io/fipu-praktikum/praktikum-demo-app:bfa079d4…

# helm/shortener/templates/api.yaml
  name: {{ .Release.Name }}-api
  replicas: {{ .Values.api.replicaCount }}
  image: "{{ .Values.api.image.repository }}:{{ .Values.api.image.tag }}"
```

- **`{{ … }}`** je Go template, kao Jinja2 u Ansibleu. Helm ga zamijeni prije nego što pošalje YAML clusteru.
- **`.Values.api.replicaCount`** čita `api.replicaCount` iz values datoteka. Kasnija datoteka (`-f values-dev.yaml`) nadjačava raniju (`values.yaml`).
- **`.Release.Name`** je ime instalacije (`helm install shortener …`). Zato su objekti `shortener-api`, `shortener-db`, `shortener-cache`, pa se dvije instalacije u istom namespaceu ne sudaraju.

```yaml
          resources:
            {{- toYaml .Values.api.resources | nindent 12 }}
```

**`toYaml`** pretvori cijeli blok iz values u YAML, a **`nindent 12`** ga uvuče za 12 razmaka. `{{-` s crticom briše razmak i novi red ispred, da YAML ostane ispravno uvučen.

```yaml
      annotations:
        checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
```

Podovi čitaju varijable iz ConfigMapa samo pri pokretanju. Ova anotacija je hash ConfigMapa: kad se ConfigMap promijeni, promijeni se i predložak poda, pa Deployment sam napravi rolling update.

## `values.yaml` i okruženja

```yaml
api:
  replicaCount: 2
  image:
    repository: ghcr.io/fipu-praktikum/praktikum-demo-app
    tag: bfa079d4ee815df90c0d91c42c4d1254aefc34b4
existingSecret: shortener-db
ingress:
  enabled: true
  className: traefik
  host: ""
```

- **`image.tag`** je jedina stvar koja se mijenja za novi deploy. U GitOpsu je to commit koji mijenja ovaj redak u `values-dev.yaml`.
- **`existingSecret`**: chart **ne pravi** Secret s lozinkom, nego koristi postojeći (`make k8s-secret NS=…`). Values su u gitu, a lozinka ne smije biti.
- **`host: ""`** znači svaki host, pa aplikacija radi na `http://localhost`.

`values-dev.yaml` i `values-prod.yaml` sadrže **samo razlike**. Usporedba:

```bash
diff <(helm template s helm/shortener -f helm/shortener/values-dev.yaml) \
     <(helm template s helm/shortener -f helm/shortener/values-prod.yaml)
```

## `templates/ingress.yaml`

```yaml
{{- if .Values.ingress.enabled }}
…
      {{- with .Values.ingress.host }}
      host: {{ . }}
      {{- end }}
{{- end }}
```

- **`if`**: cijeli Ingress postoji samo kad je `ingress.enabled: true`.
- **`with`**: redak `host` se ispiše samo kad host nije prazan; unutar bloka `.` je ta vrijednost.
