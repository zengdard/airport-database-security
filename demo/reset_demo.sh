#!/usr/bin/env bash
# Rebuild AirportDB from the scripts so the demo starts from the seed state.
# Use this before recording: seats, luggage and contact data go back to 02_seed.sql.
set -euo pipefail

CONTAINER="${CONTAINER:-airport-sql}"
PASSWORD="${DEMO_PASSWORD:-Airport#2026!Demo}"
SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
HERE="$(cd "$(dirname "$0")/.." && pwd)"

echo "Dropping AirportDB..."
if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Starting container $CONTAINER..."
  docker start "$CONTAINER" >/dev/null
  for _ in $(seq 1 30); do
    docker exec "$CONTAINER" "$SQLCMD" -S localhost -U sa -P "$PASSWORD" -C \
      -Q "SELECT 1" >/dev/null 2>&1 && break
    sleep 2
  done
fi
docker exec "$CONTAINER" "$SQLCMD" -S localhost -U sa -P "$PASSWORD" -C \
  -Q "IF DB_ID('AirportDB') IS NOT NULL BEGIN ALTER DATABASE AirportDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE AirportDB; END"

echo "Rebuilding from sql/00..06..."
cd "$HERE"
CONTAINER="$CONTAINER" SA_PASSWORD="$PASSWORD" ./run_all.sh

echo
echo "Database reset. Run ./demo/run_demo.sh"
