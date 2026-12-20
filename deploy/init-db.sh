#!/usr/bin/env bash
# Upload this file to the VPS and run: bash init-db.sh
# Also accepts an SSH destination when invoked from the development machine.
set -euo pipefail
umask 077

if (( $# )); then
  ssh "$@" 'set -eu
    installer=$(mktemp)
    trap "rm -f -- \"$installer\"" EXIT
    cat > "$installer"
    bash "$installer"' < "$0"
  exit 0
fi

# For a custom location, use the same absolute path as the Actions variable.
stack_dir="${AITRADING_STACK_DIR:-$HOME/aitrading/AITradingSystem}"
[[ $stack_dir == /* ]] || { echo "AITRADING_STACK_DIR must be an absolute path." >&2; exit 1; }
for tool in docker flock jq openssl; do
  command -v "$tool" >/dev/null || { echo "Install $tool before running this script." >&2; exit 1; }
done
mkdir -p -- "$stack_dir"
cd "$stack_dir"
exec 9>.init-db.lock
flock -w 120 9
work_dir=$(mktemp -d .init-db.XXXXXXXX)
trap 'rm -rf -- "$work_dir"' EXIT

# Keep both Compose files inside this installer so it can run on its own.
install_config() {
  local target=$1
  local staged="$work_dir/$target"
  cat > "$staged"
  if [[ -e $target ]]; then
    # Older installations have a different introductory comment.
    if ! cmp -s <(sed -n '/^[^#[:space:]]/,$p' "$target") <(sed -n '/^[^#[:space:]]/,$p' "$staged"); then
      echo "Review the existing config first: $stack_dir/$target" >&2
      exit 1
    fi
  else
    mv "$staged" "$target"
  fi
}

docker info >/dev/null
docker compose version
install_config docker-compose.yml <<'BASE_COMPOSE'
# Production stack. Apply docker-compose.override.yml for VPS port bindings.
services:
  database:
    image: pgvector/pgvector:pg17-trixie
    container_name: aitrading-db
    restart: unless-stopped
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is required}
      POSTGRES_DB: aitrading
    volumes:
      - postgres_data_ai:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres -d aitrading"]
      interval: 5s
      timeout: 5s
      retries: 10
      start_period: 10s

  backend:
    build:
      context: ../AITradingSystem-backend
      dockerfile: Dockerfile
    image: aitrading-backend:latest
    container_name: aitrading-backend
    restart: unless-stopped
    environment:
      - DATABASE_URL=postgresql+psycopg://postgres:${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is required}@database:5432/aitrading
      - AUTH_SECRET=${AUTH_SECRET:?AUTH_SECRET is required}
      - ADMIN_USERNAME=${ADMIN_USERNAME:-admin}
      - ADMIN_PASSWORD=${ADMIN_PASSWORD:?ADMIN_PASSWORD is required}
      - CORS_ORIGINS=${CORS_ORIGINS:-*}
      - LLM_ALLOWED_ORIGINS=${LLM_ALLOWED_ORIGINS:-}
      - ORDER_SYNC_INTERVAL_S=${ORDER_SYNC_INTERVAL_S:-60}
      - EXPERIENCE_EXTRACTION_ENABLED=${EXPERIENCE_EXTRACTION_ENABLED:-true}
      - EXPERIENCE_EXTRACTION_INTERVAL_S=${EXPERIENCE_EXTRACTION_INTERVAL_S:-300}
      - EXPERIENCE_LLM_MODEL=${EXPERIENCE_LLM_MODEL:-}
    ports:
      - "127.0.0.1:8888:8000"
    depends_on:
      database:
        condition: service_healthy
    volumes:
      - backend_data:/app/data

  frontend:
    build:
      context: ../AITradingSystem-frontend-new
      dockerfile: Dockerfile
      args:
        BACKEND_INTERNAL_URL: http://backend:8000
        NEXT_PUBLIC_API_URL: ${NEXT_PUBLIC_API_URL:-${VITE_API_BASE_URL:-}}
        NEXT_PUBLIC_WS_URL: ${NEXT_PUBLIC_WS_URL:-}
    image: aitrading-frontend:latest
    container_name: aitrading-frontend
    environment:
      BACKEND_INTERNAL_URL: http://backend:8000
    restart: unless-stopped
    ports:
      - "${FRONTEND_PORT:-3333}:3000"
    depends_on:
      - backend

volumes:
  postgres_data_ai:
  backend_data:
BASE_COMPOSE

install_config docker-compose.override.yml <<'VPS_COMPOSE'
# Apply after AITradingSystem/docker-compose.yml on the shared VPS.
name: aitrading
services:
  backend:
    ports: !override
      - "127.0.0.1:${AITRADING_BACKEND_PORT:-8889}:8000"
  frontend:
    ports: !override
      - "127.0.0.1:${FRONTEND_PORT:-3333}:3000"
VPS_COMPOSE

# A volume with an existing cluster needs its original credentials.
if [[ ! -e .env ]]; then
  volumes=$(docker volume ls --format '{{.Name}}')
  if grep -Fxq aitrading_postgres_data_ai <<<"$volumes"; then
    echo "Existing database volume found. Restore $stack_dir/.env first." >&2
    exit 1
  fi
  db_password=$(openssl rand -hex 32)
  auth_secret=$(openssl rand -hex 32)
  admin_password=$(openssl rand -hex 20)
  cat > "$work_dir/.env" <<EOF
COMPOSE_PROJECT_NAME=aitrading
POSTGRES_PASSWORD=$db_password
AUTH_SECRET=$auth_secret
ADMIN_USERNAME=admin
ADMIN_PASSWORD=$admin_password
CORS_ORIGINS=http://127.0.0.1:3333,http://localhost:3333
FRONTEND_PORT=3333
AITRADING_BACKEND_PORT=8889
EOF
  mv "$work_dir/.env" .env
fi
chmod 600 .env
unset POSTGRES_PASSWORD AUTH_SECRET ADMIN_PASSWORD
compose=(docker compose -p aitrading --env-file .env -f docker-compose.yml -f docker-compose.override.yml)
"${compose[@]}" config --quiet
"${compose[@]}" up -d --no-deps --no-build --no-recreate --wait --wait-timeout 180 database

# Use the password in the stack's .env to check TCP access, including on retries.
password=$("${compose[@]}" config --format json | jq -er '.services.database.environment.POSTGRES_PASSWORD')
for attempt in {1..30}; do
  if "${compose[@]}" exec -T database pg_isready -q -h 127.0.0.1 -U postgres -d aitrading; then
    break
  fi
  if (( attempt == 30 )); then
    echo "Database did not accept TCP connections. Check the database logs." >&2
    exit 1
  fi
  sleep 1
done
{
  printf '%s\n' "$password"
  cat <<'SQL'
CREATE EXTENSION IF NOT EXISTS vector;
SELECT current_database() AS database, extversion AS pgvector,
       '[1,2,3]'::vector <-> '[1,2,3]'::vector AS distance
FROM pg_extension WHERE extname = 'vector';
SQL
} | "${compose[@]}" exec -T database sh -ec '
  IFS= read -r PGPASSWORD
  export PGPASSWORD
  exec psql -X -w -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d aitrading
'
"${compose[@]}" ps database
printf 'AITradingSystem database ready. Configuration: %s/.env\n' "$stack_dir"
