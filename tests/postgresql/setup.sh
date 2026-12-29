#!/bin/sh
# Prepares the PostgreSQL of tools/checks/postgresql.py: run once by the image, before it accepts
# connections. Each user of logins.vex has its own way to log in.
set -e
cd "$PGDATA"

# A certificate for "db", signed by an authority that the program is given.
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=Vex test authority" -keyout authority.key -out authority.pem 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=db" -keyout server.key -out server.csr 2>/dev/null
printf 'subjectAltName=DNS:db\n' > names
openssl x509 -req -in server.csr -CA authority.pem -CAkey authority.key -CAcreateserial -days 30 -extfile names -out server.crt 2>/dev/null
chmod 600 server.key
cp authority.pem /shared/authority.pem

cat >> postgresql.conf <<END
ssl = on
max_connections = 30
END

cat > pg_hba.conf <<END
local   all  all                 trust
host    all  trusted    all      trust
host    all  old        all      md5
host    all  clear      all      password
hostssl all  safe       all      scram-sha-256
hostnossl all safe      all      reject
host    all  all        all      scram-sha-256
END

psql -v ON_ERROR_STOP=1 -U postgres -q <<END
create role trusted login;
create role clear login password 'secret';
create role safe login password 'secret';
set password_encryption = 'md5';
create role old login password 'secret';
END
