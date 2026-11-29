#!/bin/sh
# Javni ključ dolazi iz varijable SSH_PUBLIC_KEY (make server-up), ne iz imagea.
set -e
if [ -z "${SSH_PUBLIC_KEY:-}" ]; then
  echo "SSH_PUBLIC_KEY nije postavljen" >&2
  exit 1
fi
echo "$SSH_PUBLIC_KEY" > /home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys
chmod 600 /home/deploy/.ssh/authorized_keys
exec /usr/sbin/sshd -D -e
