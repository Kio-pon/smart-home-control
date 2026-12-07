#!/bin/sh
# Applies the project migrations once Supabase Auth has created auth.users.
set -e
export PGPASSWORD="$POSTGRES_PASSWORD"
q() { psql -h db -U postgres -d postgres -v ON_ERROR_STOP=1 -tA "$@"; }
for i in $(seq 1 60); do
  [ "$(q -c "select to_regclass('auth.users') is not null")" = t ] && break
  sleep 2
done
for f in /migrations/*.sql; do
  v=$(basename "$f" .sql)
  if [ -z "$(q -c "select 1 from devstack.applied_migrations where version = '$v'")" ]; then
    echo "applying $v"
    q -1 -f "$f" -c "insert into devstack.applied_migrations (version) values ('$v')"
  fi
done
q -c "notify pgrst, 'reload schema'"
echo "migrations done"
