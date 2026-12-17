#!/usr/bin/env bash
# Verify the existing deployment without starting, replacing or stopping services.
set -euo pipefail

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }
usage() { echo "Usage: bash check-deployment.sh [database|backend|all]"; }

stage=${1:-all}
case "$stage" in
  database|backend|all) ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
stack_dir="${AITRADING_STACK_DIR:-$HOME/aitrading/AITradingSystem}"
[[ $stack_dir == /* ]] || fail "AITRADING_STACK_DIR must be an absolute path."
[[ -r $stack_dir/.env ]] || fail "Check the stack directory and .env in $stack_dir."
cd "$stack_dir"
unset POSTGRES_PASSWORD AUTH_SECRET ADMIN_PASSWORD
compose=(docker compose -p aitrading --env-file .env -f docker-compose.yml -f docker-compose.override.yml)
"${compose[@]}" config --quiet
"${compose[@]}" ps

# Use the same password as the application. Keep it out of arguments and logs.
password=$("${compose[@]}" config --format json | jq -er '.services.database.environment.POSTGRES_PASSWORD')
version=$(
  # The shell inside the container receives the SQL statement as $1.
  # shellcheck disable=SC2016
  printf '%s\n' "$password" | "${compose[@]}" exec -T database sh -ec '
    IFS= read -r PGPASSWORD
    export PGPASSWORD PGCONNECT_TIMEOUT=5
    exec psql -X -w -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d aitrading -Atc "$1"
  ' sh "SELECT extversion FROM pg_extension WHERE extname = 'vector'"
)
unset password
[[ -n $version ]] || fail "The vector extension is missing from the aitrading database."
printf 'Database OK (pgvector %s)\n' "$version"
if [[ $stage == database ]]; then exit 0; fi

show_release() {
  local service=$1 container
  container=$("${compose[@]}" ps -q "$service")
  [[ -n $container ]] || fail "$service is not running."
  docker inspect --format '{{.Name}} version={{index .Config.Labels "org.opencontainers.image.version"}} revision={{index .Config.Labels "org.opencontainers.image.revision"}}' "$container"
}

show_release backend
backend=$("${compose[@]}" port backend 8000)
curl -fsS --max-time 5 "http://$backend/health" | jq -e '.status == "ok"' >/dev/null \
  || fail "Expected a healthy backend at http://$backend/health."
echo "Backend OK at http://$backend/health"
if [[ $stage == backend ]]; then exit 0; fi

show_release frontend
frontend=$("${compose[@]}" port frontend 3000)
check_http() {
  local path=$1 expected=$2 status
  status=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "http://$frontend$path")
  [[ $status == "$expected" ]] || fail "$path returned HTTP $status. Expected $expected."
  printf '%s OK (HTTP %s)\n' "$path" "$status"
}
check_http /login 200
check_http /api/auth/me 401
echo "Frontend and anonymous API proxy OK at http://$frontend"
