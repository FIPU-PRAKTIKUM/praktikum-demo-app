# „Server” za vježbe s Ansibleom: čisti Ubuntu sa SSH-om i ničim drugim.
# Ansible ga konfigurira kao pravi VM. Pokretanje: make server-up (iz korijena repozitorija).
FROM ubuntu:24.04

# Samo ono bez čega Ansible ne može: SSH za spajanje, Python za module, sudo za become.
# python3-apt i popis paketa (apt lists) ima svaki pravi Ubuntu server; bez njih
# modul apt ne radi u --check načinu, jer tada ne smije ništa instalirati ni osvježiti.
RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-server python3 python3-apt sudo \
 && mkdir -p /run/sshd

# Korisnik kojim se Ansible spaja. Lozinke nema; ulazi se samo SSH ključem.
RUN useradd --create-home --shell /bin/bash deploy \
 && echo 'deploy ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/deploy \
 && chmod 440 /etc/sudoers.d/deploy \
 && install -d -m 700 -o deploy -g deploy /home/deploy/.ssh \
 && sed -i 's/^#\?PasswordAuthentication .*/PasswordAuthentication no/' /etc/ssh/sshd_config

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 22 80 5432
ENTRYPOINT ["/entrypoint.sh"]
