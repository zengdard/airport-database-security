#!/usr/bin/env bash
# Run the two-user demo against the SQL Server container.
#
#   ./demo/run_demo.sh            # two users + administrator contrast, with pauses
#   PAUSE=0 ./demo/run_demo.sh    # no pauses (for a test or a screen recording tool)
#   CONTAINER=my-sql ./demo/run_demo.sh
#
# The pauses are there so you can explain each block while recording.
set -euo pipefail

CONTAINER="${CONTAINER:-airport-sql}"
PASSWORD="${DEMO_PASSWORD:-Airport#2026!Demo}"
SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
HERE="$(cd "$(dirname "$0")" && pwd)"
PAUSE="${PAUSE:-1}"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "Container $CONTAINER is not running. Start it first (see README)."
  exit 1
fi

run_as() {
  local login="$1" file="$2"
  docker exec -i "$CONTAINER" "$SQLCMD" -S localhost -U "$login" -P "$PASSWORD" \
    -C -d AirportDB -b -I -f 65001 -W -s "|" < "$file"
}

step() {
  echo
  echo "======================================================================"
  echo "  $1"
  echo "======================================================================"
  if [ "$PAUSE" = "1" ]; then
    read -r -p "  [Enter] when you are ready... " _
  fi
}

step "USER 1 - demo_passenger : Anna Weber, passenger"
run_as demo_passenger "$HERE/01_passenger.sql"

step "USER 2 - demo_checkin : Claire Muller, check-in agent for flights 1-3"
run_as demo_checkin "$HERE/02_checkin_agent.sql"

step "COMPARISON - sa : what exists behind the row filters"
run_as sa "$HERE/03_compare_admin.sql"

echo
echo "Demo finished."
