# infra/ansible/

**8. tjedan.** Pet malih playbooka koja konfiguriraju tri „servera”: `web1`, `web2` i `db1`, čisti Ubuntu u Docker kontejnerima, na koje se Ansible spaja SSH-om kao na prave VM-ove.

Lekcija s teorijom i zadatkom: [`docs/week-08-ansible.md`](../../docs/week-08-ansible.md).

```bash
make server-up                 # iz korijena repozitorija: digni web1, web2, db1 (SSH 2221-2223)
cd infra/ansible
ansible all -m ping            # Ansible se može spojiti
ansible-playbook 01-paketi.yml
ansible-playbook 02-korisnik-i-datoteke.yml
ansible-playbook 03-nginx.yml  # zatim otvori http://localhost:8081 (web1) i :8082 (web2), te /health
ansible-playbook 04-postgresql.yml   # zatim: psql -h localhost -p 5433 -U student praktikum (lozinka student123)
ansible-playbook 05-facts-petlje-uvjeti.yml   # facts, register, when, petlje; --tags info za brzi pregled
ansible-playbook site.yml      # ili sve gore odjednom, redom 01–05
make -C ../.. server-down      # obriši servere i kreni od nule
```

## Datoteke

| Datoteka | Što je |
| --- | --- |
| `server/` | Dockerfile „servera” (isti image za sva tri): Ubuntu 24.04 + SSH + Python + korisnik `deploy` sa sudom |
| `ansible.cfg` | postavke koje vrijede kad radiš iz ove mape |
| `inventory.ini` | popis strojeva i kako se spojiti na njih |
| `01-paketi.yml` | paketi iz popisa u varijabli, `state: absent`, vremenska zona (`file` + `state: link`); idempotentnost |
| `02-korisnik-i-datoteke.yml` | korisnik, mape, datoteka, `lineinfile`, grupa i tim korisnika u petlji, template s varijablama |
| `03-nginx.yml` | dva playa: na `web` nginx (konfiguracija i stranica iz templatea, handler, `flush_handlers`, provjera `/health` s `uri`), na `db` PostgreSQL |
| `04-postgresql.yml` | PostgreSQL za spajanje izvana: `lineinfile`, korisnik i baza, `become_user` |
| `05-facts-petlje-uvjeti.yml` | facts, `register`, `assert`, `when`, `stat`, petlje po popisu i rječniku, tagovi |
| `site.yml` | poziva 01–05 redom (`import_playbook`); jedna naredba za cijelu infrastrukturu |
| `templates/` | Jinja2 predlošci (`.j2`): `motd`, `index.html`, `nginx-site.conf` |
| `.ssh/` | SSH ključ koji `make server-up` napravi; **nije u gitu** |

---

## `inventory.ini`

```ini
[web]
web1 ansible_port=2221 boja=steelblue
web2 ansible_port=2222 boja=seagreen

[db]
db1 ansible_port=2223

[all:vars]
ansible_host=127.0.0.1
ansible_user=deploy
ansible_ssh_private_key_file=.ssh/id_ed25519
```

- **`[web]`** i **`[db]`** su grupe. Playbook kaže `hosts: web` i izvrši se na svim strojevima u njoj; `hosts: all` znači sve servere.
- **`web1`**, **`web2`**, **`db1`** su imena koja biraš sam. Iza imena je kako se spojiti; ovdje se razlikuje samo port.
- **`boja=steelblue`** je **host var**: varijabla koja vrijedi samo za taj server. `index.html.j2` je koristi, pa web1 i web2 imaju istu stranicu u drugoj boji.
- **`[all:vars]`** su postavke zajedničke svim serverima: adresa, korisnik i ključ.

| Playbook | `hosts` | Gdje se izvrši |
| --- | --- | --- |
| `01-paketi.yml` | `all` | web1, web2, db1 |
| `02-korisnik-i-datoteke.yml` | `all` | web1, web2, db1 |
| `03-nginx.yml` | `web`, pa `db` | nginx na web1, web2; PostgreSQL na db1 |
| `04-postgresql.yml` | `db` | db1: baza otvorena za spajanje, korisnik `student`, baza `praktikum` |
| `05-facts-petlje-uvjeti.yml` | `all` | sva tri; neki taskovi samo na `web` ili `db` (`when`) |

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
| `apt` | paketi (Ubuntu/Debian): `present`, `absent` | 01, 03, 04 |
| `user`, `group` | korisnici i grupe | 02 |
| `file` | mape, dozvole, vlasnik, simboličke poveznice | 01, 02, 05 |
| `copy` | datoteka s fiksnim sadržajem | 02, 05 |
| `lineinfile` | jedan redak u datoteci, ostatak se ne dira | 02, 04, 05 |
| `template` | datoteka iz `.j2` predloška s varijablama | 02, 03 |
| `service` | pokreni, zaustavi, ponovno učitaj servis | 03, 04 |
| `uri` | HTTP zahtjev, npr. provjera `/health` | 03 |
| `debug`, `assert` | ispiši vrijednost; provjeri uvjet i padni ako nije ispunjen | 03, 05 |
| `stat`, `slurp` | podaci o datoteci; sadržaj datoteke | 05 |
| `command` | naredba, samo kad modula nema (uz `changed_when`) | 05 |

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

## Petlje

```yaml
    - name: Napravi podmape u projektu
      ansible.builtin.file:
        path: "/home/{{ korisnik }}/projekt/{{ item }}"
        state: directory
      loop: [logs, data, backup]
```

Task se izvrši jednom za svaku stavku, a trenutna stavka je `item`. Stavka može biti i rječnik (`item.ime`, `item.shell`). Rječnik iz `vars` se u popis pretvori filtrom `dict2items` (`item.key`, `item.value`). Primjeri: `02-korisnik-i-datoteke.yml`, `05-facts-petlje-uvjeti.yml`.

U templateu je petlja `{% for %}`:

```jinja
{% for z in znacajke %}
    <li>{{ z }}</li>
{% endfor %}
```

## `register` i `when`

```yaml
    - name: Postoji li nginx na serveru?
      ansible.builtin.stat:
        path: /usr/sbin/nginx
      register: nginx_bin                 # rezultat taska u varijablu

    - name: Javi gdje nginxa nema
      ansible.builtin.debug:
        msg: "Na {{ inventory_hostname }} nema nginxa"
      when: not nginx_bin.stat.exists     # inače "skipping"
```

- **`register`** spremi što je modul vratio. Što je unutra, pokaže `debug: var=nginx_bin`.
- **`when`** je uvjet bez `{{ }}`. Česti uvjeti: `'web' in group_names` (server je u grupi), `ansible_facts['distribution'] == 'Ubuntu'`, rezultat prethodnog taska.
- **`changed_when: false`** na `command` koji samo čita: bez toga je task uvijek `changed`.
- **`tags`** označe taskove; `--tags info` izvrši samo njih.

## `site.yml`: sve jednom naredbom

```yaml
- name: Paketi
  ansible.builtin.import_playbook: 01-paketi.yml
  tags: paketi
- name: Nginx i PostgreSQL
  ansible.builtin.import_playbook: 03-nginx.yml   # tagovi nginx i baza su na playovima unutra
# … 02, 04, 05
```

`import_playbook` uključi playbook kao da je napisan na tom mjestu. Svaki playbook i dalje radi i samostalno. Ime `site.yml` je dogovor: tko otvori repozitorij, zna da je to ulazna točka.

```bash
ansible-playbook site.yml                     # sve, redom
ansible-playbook site.yml --limit web         # sve, samo na web1 i web2
ansible-playbook site.yml --tags baza         # samo PostgreSQL (03 dio za db + 04)
ansible-playbook site.yml --list-tasks        # popis bez izvršavanja
```

Redoslijed je bitan: `04-postgresql.yml` treba PostgreSQL koji instalira `03-nginx.yml`.
