# 8. tjedan — Configuration management: Ansible

U 2. tjednu bash skripta je radila posao na serveru: instaliraj, napravi mapu, kopiraj. Pokreneš je drugi put i pukne, jer mapa već postoji. Ansible radi isti posao drugačije: opišeš **kakav server treba biti**, a Ansible napravi samo ono što fali. Pokreneš ga deset puta, rezultat je isti.

Na kraju ovog tjedna trebao bi znati:

- objasniti što je configuration management i što znači da je Ansible **idempotentan**,
- napisati inventory i spojiti se na server (`ansible all -m ping`),
- pokrenuti ad-hoc naredbu,
- napisati playbook s nekoliko taskova i pročitati njegov izlaz (`ok`, `changed`),
- koristiti varijable, template i handler.

---

## 1. Kako Ansible radi

| Pojam | Što je |
| --- | --- |
| **control node** | tvoje računalo, na kojem je instaliran Ansible |
| **managed node** | server kojim Ansible upravlja; treba mu samo **SSH i Python**, ništa se ne instalira |
| **inventory** | popis servera, složen u grupe |
| **modul** | jedna operacija: `apt`, `user`, `file`, `template`, `service`… |
| **task** | jedan poziv modula s parametrima |
| **playbook** | YAML datoteka s taskovima koji se izvršavaju redom na grupi servera |

Ansible se spoji SSH-om, pošalje mali Python program za svaki task, izvrši ga i obriše. Na serveru ne ostaje nikakav agent.

### Idempotentnost

| Bash skripta | Ansible |
| --- | --- |
| `mkdir /home/student/projekt` | `file: path=/home/student/projekt state=directory` |
| „napravi mapu” | „mapa **treba postojati**” |
| drugi put: `File exists`, skripta pada | drugi put: mapa postoji, `ok`, ništa se ne radi |

Svaki task javi jedno od:

- **`ok`** (zeleno) — stanje je već bilo dobro, ništa nije promijenjeno,
- **`changed`** (žuto) — Ansible je nešto promijenio,
- **`failed`** (crveno) — greška; playbook staje za taj server.

Na kraju je `PLAY RECAP`. **Drugo pokretanje istog playbooka mora dati `changed=0`.** To je najbolji test da je playbook dobro napisan.

---

## 2. Server za vježbu

Ne treba pravi VM: „serveri” su tri Ubuntu kontejnera sa SSH-om ([`infra/ansible/server/`](../infra/ansible/server/)). Ansible ih ne razlikuje od VM-ova u cloudu.

| Server | Grupa | SSH | Web |
| --- | --- | --- | --- |
| `web1` | `web` | 2221 | http://localhost:8081 |
| `web2` | `web` | 2222 | http://localhost:8082 |
| `db1` | `db` | 2223 | PostgreSQL na `localhost:5433` (nakon `04-postgresql.yml`) |

```bash
make server-up          # napravi SSH ključ (jednom) i digne web1, web2 i db1
make server-down        # obriše sve servere; sljedeći server-up je opet potpuno čist
```

Ansible se instalira samo na tvoje računalo (na Windowsu **u WSL-u**):

```bash
# macOS
brew install ansible
# Ubuntu / WSL
sudo apt install -y ansible
ansible --version
```

---

## 3. Inventory i prvi kontakt

[`infra/ansible/inventory.ini`](../infra/ansible/inventory.ini):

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

- **`[web]`** i **`[db]`** su grupe. Playbook s `hosts: web` izvrši se na `web1` i `web2`, a `hosts: all` na sva tri.
- **`[all:vars]`** su postavke zajedničke svim serverima, da se ne ponavljaju u svakom retku. Razlikuje ih samo port.

```bash
cd infra/ansible
ansible all -m ping                       # tri puta "pong": Ansible se spojio i našao Python
```

**Ad-hoc naredbe** su jedan modul, odmah, bez playbooka. Zgodne za brzu provjeru:

```bash
ansible web -a "uptime"                   # bilo koja naredba (modul command), samo na grupi web
ansible db1 -a "hostname"                 # samo jedan server
ansible web -a "df -h /"
ansible web -m ansible.builtin.setup -a "filter=ansible_distribution*"   # facts o serveru
ansible web -b -m ansible.builtin.apt -a "name=tree state=present"       # -b = sudo
```

Za sve što se ponavlja piše se playbook.

---

## 4. Četiri playbooka

Kod je u [`infra/ansible/`](../infra/ansible/), objašnjenje u [README-u](../infra/ansible/README.md). Svaki sljedeći dodaje nešto novo.

### 4.1 `01-paketi.yml`: idempotentnost

```yaml
- name: Osnovni paketi
  hosts: web
  become: true
  tasks:
    - name: Instaliraj curl, htop i tree
      ansible.builtin.apt:
        name: [curl, htop, tree]
        state: present
        update_cache: true
        cache_valid_time: 3600
```

```bash
ansible-playbook 01-paketi.yml            # changed=1
ansible-playbook 01-paketi.yml            # changed=0 ← idempotentnost
```

`become: true` znači sudo: instalacija paketa traži root. Playbook ima `hosts: all`, pa se izvrši na sva tri servera odjednom. Ograničiti ga možeš s `--limit`:

```bash
ansible-playbook 01-paketi.yml --limit db  # samo grupa db
```

### 4.2 `02-korisnik-i-datoteke.yml`: varijable i template

```yaml
  vars:
    korisnik: student
    poruka: "Ovim serverom upravlja Ansible."
  tasks:
    - name: Napravi korisnika
      ansible.builtin.user:
        name: "{{ korisnik }}"
    - name: Napravi mapu
      ansible.builtin.file:
        path: "/home/{{ korisnik }}/projekt"
        state: directory
    - name: Poruka pri prijavi iz templatea
      ansible.builtin.template:
        src: templates/motd.j2
        dest: /etc/motd
```

- **`{{ varijabla }}`** je Jinja2. Vrijednost se može nadjačati iz naredbenog retka: `-e korisnik=ana`.
- **`copy`** piše fiksni sadržaj, a **`template`** prvo zamijeni varijable u `.j2` datoteci.
- U templateu se mogu koristiti i **facts** koje Ansible skupi sa servera, npr. `{{ ansible_facts["distribution"] }}` → `Ubuntu`.

```bash
ansible-playbook 02-korisnik-i-datoteke.yml
ssh -p 2221 -i .ssh/id_ed25519 deploy@127.0.0.1     # web1; pri prijavi se vidi poruka iz templatea
```

### 4.3 `03-nginx.yml`: servis i handler

```yaml
  vars:
    naslov: "Pozdrav iz praktikuma!"
  tasks:
    - name: Instaliraj nginx
      ansible.builtin.apt: { name: nginx, state: present }
    - name: Pokreni nginx
      ansible.builtin.service: { name: nginx, state: started }
    - name: Postavi početnu stranicu
      ansible.builtin.template:
        src: templates/index.html.j2
        dest: /var/www/html/index.html
      notify: Ponovno učitaj nginx
  handlers:
    - name: Ponovno učitaj nginx
      ansible.builtin.service: { name: nginx, state: reloaded }
```

```bash
ansible-playbook 03-nginx.yml
curl localhost:8081                       # web1; ili u pregledniku: http://localhost:8081
curl localhost:8082                       # web2: ista stranica, drugo ime servera
```

U istoj datoteci je i **drugi play**, za grupu `db`. Jedan playbook može imati više playova, svaki za svoje servere:

```yaml
- name: Baza podataka
  hosts: db
  become: true
  tasks:
    - name: Instaliraj PostgreSQL
      ansible.builtin.apt: { name: postgresql, state: present }
    - name: Pokreni PostgreSQL
      ansible.builtin.service: { name: postgresql, state: started }
```

Nginx tako dobiju samo `web1` i `web2`, a PostgreSQL samo `db1`. Provjera:

```bash
ansible db -b -a "pg_lsclusters"          # Status: online
```

**Handler** je task koji se izvrši samo kad ga neki drugi task pozove (`notify`) **i** taj task je bio `changed`. Stranica se nije promijenila → nginx se ne dira.

```bash
ansible-playbook 03-nginx.yml -e 'naslov="Nova verzija"' --diff   # diff stranice + handler
ansible-playbook 03-nginx.yml                                     # vraća naslov iz playbooka
```

Zadnji primjer pokazuje važnu stvar: **playbook je izvor istine**. Ručna izmjena na serveru nestane pri sljedećem pokretanju.

### 4.4 `04-postgresql.yml`: spajanje na bazu

`03-nginx.yml` je instalirao PostgreSQL, ali on sluša samo na samom serveru i nema korisnika s lozinkom. `04-postgresql.yml` ga otvori za spajanje izvana:

| Task | Modul | Što radi |
| --- | --- | --- |
| paketi `python3-psycopg2`, `acl` | `apt` | trebaju modulima za PostgreSQL i za `become_user` |
| `listen_addresses = '*'` | `lineinfile` | baza sluša na mreži, ne samo na localhostu |
| `host all all 0.0.0.0/0 scram-sha-256` | `lineinfile` | u `pg_hba.conf`: spajanje s lozinkom s bilo koje adrese |
| korisnik `student` | `community.postgresql.postgresql_user` | korisnik baze s lozinkom |
| baza `praktikum` | `community.postgresql.postgresql_db` | baza čiji je vlasnik `student` |

- **`lineinfile`** osigura da je jedan redak u datoteci takav kakav treba biti. S `regexp` zamijeni postojeći redak, bez njega doda novi ako ga nema.
- **`become_user: postgres`**: korisnika i bazu smije napraviti samo administrator baze, Linux korisnik `postgres`.
- Handler radi **`restarted`**, ne `reloaded`: promjena `listen_addresses` traži restart.
- Lozinka `student123` je u playbooku samo zato što je ovo lokalna vježba. Prava lozinka ne ide u git.

```bash
ansible-playbook 04-postgresql.yml        # changed, pa RUNNING HANDLER (restart)
ansible-playbook 04-postgresql.yml        # changed=0
```

Spajanje, lozinka `student123`:

```bash
# 1. s računala: db1 je izložen na portu 5433 (treba psql, DBeaver ili sl.)
psql -h localhost -p 5433 -U student praktikum

# 2. bez instaliranog klijenta: privremeni kontejner u istoj mreži kao serveri
docker run --rm -it --network praktikum-ansible postgres:16 psql -h db1 -U student praktikum
```

U drugom slučaju adresa je **`db1`, port 5432**: kontejner je u mreži servera i vidi ih po imenu, kao što bi aplikacija na `web1` vidjela bazu. S računala ide preko `localhost:5433`, jer je to port koji je `make server-up` otvorio prema van.

```sql
praktikum=> select current_user, current_database();
praktikum=> \conninfo
praktikum=> \q
```

Upozorenje `Module remote_tmp /var/lib/postgresql/.ansible/tmp did not exist` pri prvom pokretanju je bezopasno.

### Korisne zastavice

| Zastavica | Što radi |
| --- | --- |
| `--check` | „suho” pokretanje: pokaže što bi se promijenilo, ne mijenja ništa (vidi napomenu ispod) |
| `--diff` | pokaže razliku u datotekama (template, copy) |
| `-e var=vrijednost` | nadjača varijablu |
| `-v`, `-vvv` | više detalja kad nešto ne radi |
| `--list-tasks` | samo ispiše taskove |

`--check` ne instalira ništa, pa ne zna predvidjeti taskove koji ovise o prethodnima. Na čistom serveru `apt` javi da bi instalirao nginx, a sljedeći task padne jer servisa `nginx` još nema. Zato se `--check` koristi na serveru koji je već konfiguriran, da se vidi što bi nova izmjena promijenila:

```bash
ansible-playbook 03-nginx.yml --check --diff -e 'naslov="Nova verzija"'
```

---

## 5. Modul, a ne `shell`

Ansible ima i module `command` i `shell` koji izvrše bilo koju naredbu. Oni ne znaju je li se nešto promijenilo, pa su **uvijek `changed`** i kvare idempotentnost:

```yaml
# loše: uvijek changed, i padne drugi put
- ansible.builtin.shell: mkdir /home/student/projekt

# dobro
- ansible.builtin.file:
    path: /home/student/projekt
    state: directory
```

Pravilo: prvo potraži modul ([popis modula](https://docs.ansible.com/ansible/latest/collections/ansible/builtin/index.html)). `shell` tek kad modula nema.

---

## 6. AI kutak

AI zna napisati playbook u sekundi. Provjeri prije pokretanja:

- **`shell` i `command`** gdje postoji modul (`apt`, `file`, `user`, `service`).
- **Kratka imena modula** (`apt:` umjesto `ansible.builtin.apt:`). Radi, ali puna imena su jasnija i preporučena.
- **Zastarjeli parametri** i moduli. `ansible-doc ansible.builtin.apt` pokaže točne parametre za tvoju verziju.
- **Lozinke upisane u playbook.** Ne idu u git (za tajne postoji *Ansible Vault*).

Najbolji test: pokreni playbook **dvaput**. Ako drugi put nije `changed=0`, nešto nije u redu.

Zapiši u [`docs/ai-log.md`](ai-log.md) što je AI predložio i što si ispravio.

---

## 7. Zadatak `lab-08`

Na grani `lab-08-…`, kao PR s labelom `lab-08`, u mapi `infra/ansible/` svog repozitorija:

**Kriteriji prihvaćanja:**

- [ ] `inventory.ini` s barem dvije grupe i barem dva servera (kontejneri iz `server/` ili bilo koji Ubuntu strojevi)
- [ ] barem jedan playbook cilja samo jednu grupu (`hosts: web`, `hosts: db`)
- [ ] barem **dva** playbooka
- [ ] koriste se moduli `apt`, `file` (ili `copy`), `template` i `service`; **bez** `shell`/`command` gdje postoji modul
- [ ] barem jedna varijabla i jedan template (`.j2`)
- [ ] barem jedan handler
- [ ] drugo pokretanje svakog playbooka daje `changed=0`
- [ ] u opisu PR-a: `PLAY RECAP` prvog i drugog pokretanja
- [ ] SSH ključ (`.ssh/`) **nije** u gitu
- [ ] ako si koristio AI, zapis u `docs/ai-log.md`

| Bodovi | Kriterij |
| --- | --- |
| 3 | sve ispunjeno, drugo pokretanje `changed=0` |
| 2 | radi, ali jedan-dva taska uvijek `changed` (npr. `shell`) ili nema handlera |
| 1 | playbook postoji, ali pada |
| 0 | nema playbooka |

**Rok:** početak sljedećeg termina (računa se otvaranje PR-a).

---

## Česte greške

- **`UNREACHABLE` / `Connection refused`.** Server ne radi (`docker ps`) ili je krivi port u inventoryju.
- **`Permission denied (publickey)`.** Krivi put do ključa u inventoryju, ili si pokrenuo `ansible` izvan `infra/ansible/` (putanja `.ssh/...` je relativna).
- **`ansible.cfg` se ignorira** (`[WARNING]: Ansible is being run in a world writable directory`). Repo je kloniran na `/mnt/c/...` u WSL-u. Kloniraj ga u Linux home (`~/`).
- **`Could not find the requested service nginx`** uz `--check`. Server je čist, a `--check` ne instalira paket. Prvo pokreni playbook bez `--check`.
- **`python3-apt must be installed to use check mode`.** Server nema `python3-apt`. Pravi Ubuntu serveri ga imaju, a kontejner iz `server/` ima ga od ove verzije: `make server-down && make server-up`.
- **`Missing sudo password`.** Fali `become: true`, ili korisnik na tvom serveru nema sudo bez lozinke (tada `-K`).
- **YAML greška** (`mapping values are not allowed here`). Uvlačenje razmacima, nikad tabom; iza `:` ide razmak.
- **`{{ var }}` na početku vrijednosti bez navodnika.** `name: {{ korisnik }}` je greška, treba `name: "{{ korisnik }}"`.
- **Svako pokretanje je `changed`.** `shell`/`command` task. Zamijeni ga modulom.
