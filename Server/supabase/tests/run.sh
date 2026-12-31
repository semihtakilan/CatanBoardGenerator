#!/bin/bash
# Runs the rule tests against a throwaway local Postgres: no account, no network.
#   Server/supabase/tests/run.sh
# Needs `initdb`, `pg_ctl` and `psql` (brew install postgresql@17).
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
port=${PGPORT:-54329}
trap 'pg_ctl -D "$work/db" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

initdb -D "$work/db" -U postgres -A trust --locale=C >/dev/null
pg_ctl -D "$work/db" -l "$work/log" -o "-p $port -c listen_addresses=127.0.0.1 -c unix_socket_directories=''" -w start >/dev/null

run() { PGOPTIONS='-c client_min_messages=info' psql -X -q -v ON_ERROR_STOP=1 -h 127.0.0.1 -p "$port" -U postgres -d postgres "$@"; }

run -f "$here/stub.sql"
for file in "$here"/../migrations/*.sql; do run -f "$file"; done
for file in "$here"/[0-9]*.sql; do
    echo "== $(basename "$file" .sql)"
    run -f "$file" 2>&1 | sed -e 's/^psql:[^ ]* INFO:  //' -e 's/^psql:[^ ]* ERROR:  //'
done
echo "All server rule tests passed."
