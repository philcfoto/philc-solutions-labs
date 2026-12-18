#!/usr/bin/env bash
# Runs the numbered SQL scripts inside the SQL Server container.
# Usage: ./sql/run.sh            (runs 00 -> 02: create + seed)
#        ./sql/run.sh 03_core_queries.sql
set -euo pipefail

cd "$(dirname "$0")/.."
# shellcheck disable=SC1091
[ -f .env ] && set -a && . ./.env && set +a

SQLCMD=(docker exec -i esplab-sql /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "${MSSQL_SA_PASSWORD}" -C -b)

if [ $# -gt 0 ]; then
  for f in "$@"; do
    echo ">> $f"
    "${SQLCMD[@]}" -i "/sql/$f"
  done
else
  for f in 00_create_database.sql 01_schema.sql 02_seed.sql; do
    echo ">> $f"
    "${SQLCMD[@]}" -i "/sql/$f"
  done
fi
