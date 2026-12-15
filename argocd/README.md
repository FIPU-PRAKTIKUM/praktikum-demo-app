# argocd/

**10. tjedan.** Argo CD deploya Helm chart iz [`helm/shortener/`](../helm/README.md) ravno iz gita: commit u `helm/` → promjena na clusteru, bez `kubectl apply`.

Lekcija s teorijom i zadatkom: [`docs/week-10-helm-argocd.md`](../docs/week-10-helm-argocd.md#4-argo-cd).

```bash
make ingress-up                          # Traefik, aplikacija na http://localhost
make argocd-up                           # Argo CD; na kraju ispiše admin lozinku
make argocd-app                          # Secret (ne ide u git) + Application, čeka dok aplikacija ne odgovori
kubectl -n argocd get applications       # Synced, Healthy
curl localhost/health
```

Sučelje, u drugom terminalu (ostaje otvoren):

```bash
make argocd-ui                           # http://localhost:8080, korisnik admin, lozinka: make argocd-password
```

Argo CD radi **pull**: sam povlači promjene iz GitHuba i imagee iz GHCR-a. Ne treba mu nikakav ulazni pristup, pa radi i na laptopu iza bilo kojeg firewalla, a CI ne treba ključeve clustera.

## Datoteke

| Datoteka | Što je |
| --- | --- |
| `application.yaml` | Argo CD `Application`: koji chart, iz kojeg repozitorija i grane, u koji namespace, i da se sinkronizira sam |
| `argocd-values.yaml` | postavke Helm instalacije Argo CD-a za laptop (`make argocd-up`) |

## `application.yaml`

| Polje | Vrijednost | Značenje |
| --- | --- | --- |
| `source.repoURL` | ovaj repozitorij | odakle čita; za privatni repo treba repo Secret (vidi lekciju) |
| `source.targetRevision` | `main` | grana, tag ili commit |
| `source.path` | `helm/shortener` | mapa s chartom |
| `source.helm.valueFiles` | `values-dev.yaml` | relativno na `path` |
| `destination.namespace` | `shortener` | kamo ide aplikacija |
| `syncPolicy.automated.prune` | `true` | obriši ono čega više nema u gitu |
| `syncPolicy.automated.selfHeal` | `true` | vrati ručne izmjene na stanje iz gita |
| `syncOptions` | `CreateNamespace=true` | napravi namespace ako ne postoji |

## `argocd-values.yaml`

- **`server.insecure: true`**: UI preko HTTP-a na `make argocd-ui`, bez upozorenja o certifikatu. Samo za lokalni cluster.
- **`timeout.reconciliation: 60s`**: Argo CD provjerava git svake minute umjesto svake tri. Za demo je i dalje najbrže **Refresh** u UI-ju.
- **`dex` i `notifications` isključeni**: ne trebaju nam, a štede RAM.

## Novi image

Argo CD prati **git, ne GHCR**. Kad CI objavi novi image, promijeni `api.image.tag` u `helm/shortener/values-dev.yaml` na novi SHA i napravi commit. Rollback je `git revert` tog commita.
