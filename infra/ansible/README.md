# infra/ansible/

**8. tjedan.** Četiri mala playbooka koja konfiguriraju tri „servera”: `web1`, `web2` i `db1`, čisti Ubuntu u Docker kontejnerima, na koje se Ansible spaja SSH-om kao na prave VM-ove.

Lekcija s teorijom i zadatkom: [`docs/week-08-ansible.md`](../../docs/week-08-ansible.md).

```bash
make server-up                 # iz korijena repozitorija: digni web1, web2, db1 (SSH 2221-2223)
cd infra/ansible
ansible all -m ping            # Ansible se može spojiti
ansible-playbook 01-paketi.yml
ansible-playbook 02-korisnik-i-datoteke.yml
ansible-playbook 03-nginx.yml  # zatim otvori http://localhost:8081 (web1) i :8082 (web2)
ansible-playbook 04-postgresql.yml   # zatim: psql -h localhost -p 5433 -U student praktikum (lozinka student123)
make -C ../.. server-down      # obriši servere i kreni od nule
```

## Datoteke

| Datoteka | Što je |
| --- | --- |
| `server/` | Dockerfile „servera” (isti image za sva tri): Ubuntu 24.04 + SSH + Python + korisnik `deploy` sa sudom |
| `ansible.cfg` | postavke koje vrijede kad radiš iz ove mape |
| `inventory.ini` | popis strojeva i kako se spojiti na njih |
| `01-paketi.yml` | instalacija paketa; idempotentnost |
| `02-korisnik-i-datoteke.yml` | korisnik, mapa, datoteka, template s varijablama |
| `03-nginx.yml` | dva playa: web server (template, handler) na `web`, PostgreSQL na `db` |
| `04-postgresql.yml` | PostgreSQL za spajanje izvana: `lineinfile`, korisnik i baza, `become_user` |
| `templates/` | Jinja2 predlošci (`.j2`) |
| `.ssh/` | SSH ključ koji `make server-up` napravi; **nije u gitu** |

---

## `inventory.ini`

```ini
[web]
web1 ansible_port=2221
web2 ansible_port=2222

[db]
db1 ansible_port=2223

[all:vars]
ansible_host=127.0.0.1
ansible_user=deploy
ansible_ssh_private_key_file=.ssh/id_ed25519
```

- **`[web]`** i **`[db]`** su grupe. Playbook kaže `hosts: web` i izvrši se na svim strojevima u njoj; `hosts: all` znači sve servere.
- **`web1`**, **`web2`**, **`db1`** su imena koja biraš sam. Iza imena je kako se spojiti; ovdje se razlikuje samo port.
- **`[all:vars]`** su postavke zajedničke svim serverima: adresa, korisnik i ključ.

| Playbook | `hosts` | Gdje se izvrši |
| --- | --- | --- |
| `01-paketi.yml` | `all` | web1, web2, db1 |
| `02-korisnik-i-datoteke.yml` | `all` | web1, web2, db1 |
| `03-nginx.yml` | `web`, pa `db` | nginx na web1, web2; PostgreSQL na db1 |
| `04-postgresql.yml` | `db` | db1: baza otvorena za spajanje, korisnik `student`, baza `praktikum` |

Kontejneri su u zajedničkoj Docker mreži `praktikum-ansible`, pa se međusobno vide po imenu (`web1` dosegne `db1`).

## `ansible.cfg`

- **`inventory = inventory.ini`** — ne treba pisati `-i inventory.ini` u svaku naredbu.
- **`host_key_checking = False`** — kontejner dobije novi SSH ključ na svaki `make server-up`, pa bi SSH svaki put upozoravao. Na pravim serverima ovo ostaje uključeno.

## Građa playbooka

```yaml
- name: Web server            # play: opis
  hosts: web                  # na kojim strojevima (grupa iz inventoryja)
  become: true                # izvršavaj kao root (sudo)
  vars:                       # varijable, koriste se kao {{ naslov }}
    naslov: "Pozdrav iz praktikuma!"
  tasks:                      # koraci, redom
    - name: Instaliraj nginx  # opis koji vidiš u izlazu
      ansible.builtin.apt:    # modul: što task radi
        name: nginx           # parametri modula
        state: present
```

Svaki task poziva jedan **modul**, i svaki modul opisuje **stanje**, ne naredbu: `state: present` znači „neka paket bude instaliran”. Ako već jest, Ansible ne radi ništa i javi `ok`. Ako nije, instalira ga i javi `changed`.

| Modul | Što radi | Playbook |
| --- | --- | --- |
| `apt` | paketi (Ubuntu/Debian) | 01, 03 |
| `user` | korisnici | 02 |
| `file` | mape, dozvole, vlasnik | 02 |
| `copy` | datoteka s fiksnim sadržajem | 02 |
| `template` | datoteka iz `.j2` predloška s varijablama | 02, 03 |
| `service` | pokreni, zaustavi, ponovno učitaj servis | 03 |

## Templateovi

`templates/index.html.j2` je obična HTML datoteka s mjestima za varijable:

```html
<h1>{{ naslov }}</h1>
<p>Server: {{ inventory_hostname }} · {{ ansible_facts["distribution"] }}</p>
```

- `{{ naslov }}` dolazi iz `vars` u playbooku.
- `inventory_hostname` je ime iz inventoryja (`web1`, `web2`), pa svaki server ima svoju stranicu.
- `ansible_facts` su **facts**: podaci koje Ansible sam skupi sa servera na početku playa (`Gathering Facts`): OS, verzija, IP, memorija.

## Handler

```yaml
    - name: Postavi početnu stranicu
      ansible.builtin.template: …
      notify: Ponovno učitaj nginx

  handlers:
    - name: Ponovno učitaj nginx
      ansible.builtin.service:
        name: nginx
        state: reloaded
```

Handler se izvrši **samo ako je task koji ga zove (`notify`) bio `changed`**, i to jednom, na kraju playa. Stranica se nije promijenila → nema reloada.
