#!/usr/bin/env bash
# AAM - CLI de desarrollo
#
# Uso:
#   ./aam.sh run              Backend Go + Flutter Web en Chrome. Usa Supabase si backend/.env
#                             tiene AAM_STORAGE=supabase; si no, memoria con datos demo
#   ./aam.sh run --memory     Fuerza memoria con datos demo (ignora backend/.env)
#   ./aam.sh run --postgres   Igual, pero con PostgreSQL en Docker (servicio aam-db)
#   ./aam.sh run --supabase   Igual, pero usando la base de Supabase de backend/.env
#   ./aam.sh docker           Todo en Docker (db + api + web) via docker compose
#   ./aam.sh stop             Baja los contenedores de docker compose
#   ./aam.sh migrate status   Migraciones SQL de Supabase (backend/migrations/supabase):
#                             status | -dry-run up | up | down <versión>. Hacé backup antes.
#
# Variables opcionales: AAM_PORT (default 8000)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$ROOT/backend"
FRONTEND_DIR="$ROOT/frontend"
PORT="${AAM_PORT:-8000}"

c_cyan='\033[36m'; c_green='\033[32m'; c_yellow='\033[33m'; c_red='\033[31m'; c_off='\033[0m'
info()  { echo -e "${c_green}$*${c_off}"; }
warn()  { echo -e "${c_yellow}$*${c_off}"; }
fail()  { echo -e "${c_red}$*${c_off}" >&2; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || fail "Falta '$1' en el PATH."; }

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
}

BACKEND_PID=""
cleanup() {
  if [[ -n "$BACKEND_PID" ]] && kill -0 "$BACKEND_PID" 2>/dev/null; then
    warn "Deteniendo backend (pid $BACKEND_PID)..."
    kill "$BACKEND_PID" 2>/dev/null || true
    wait "$BACKEND_PID" 2>/dev/null || true
  fi
}

# Si quedó un backend de una corrida anterior escuchando en el puerto, lo cerramos:
# si no, el script lo confundiría con el nuevo y el front hablaría con el viejo.
stop_previous_backend() {
  curl -fs "http://localhost:$PORT/health" >/dev/null 2>&1 || return 0
  warn "Ya hay un backend en el puerto $PORT (de una corrida anterior). Cerrándolo..."
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) taskkill //F //IM aam-server.exe >/dev/null 2>&1 || true ;;
    *) pkill -f "bin/aam-server" 2>/dev/null || true ;;
  esac
  for _ in $(seq 1 20); do
    curl -fs "http://localhost:$PORT/health" >/dev/null 2>&1 || return 0
    sleep 0.25
  done
  fail "El puerto $PORT sigue ocupado por otro proceso. Cerralo o usá AAM_PORT=otro_puerto ./aam.sh run"
}

wait_for_backend() {
  local url="http://localhost:$PORT/health"
  for _ in $(seq 1 60); do
    if curl -fs "$url" >/dev/null 2>&1; then return 0; fi
    if ! kill -0 "$BACKEND_PID" 2>/dev/null; then fail "El backend termino con error."; fi
    sleep 0.5
  done
  fail "El backend no respondio en $url"
}

cmd_run() {
  local storage=""
  local db_url="postgres://aam:aam_dev_password@localhost:5432/aam?sslmode=disable"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --postgres|-p) storage="postgres" ;;
      --supabase|-s) storage="supabase" ;;
      --memory|-m)   storage="memory" ;;
      *) fail "Opcion desconocida: $1" ;;
    esac
    shift
  done

  # Sin flag: si backend/.env pide supabase, se usa supabase; si no, memoria.
  if [[ -z "$storage" ]]; then
    if grep -qE '^AAM_STORAGE=supabase' "$BACKEND_DIR/.env" 2>/dev/null; then
      storage="supabase"
    else
      storage="memory"
    fi
  fi

  need go; need flutter; need curl

  echo -e "${c_cyan}=== AAM - Modo Dev ($storage) ===${c_off}"

  if [[ "$storage" == "postgres" ]]; then
    need docker
    info "[0/3] Levantando PostgreSQL (aam-db) en Docker..."
    (cd "$ROOT" && docker compose up -d --wait aam-db)
  fi

  if [[ "$storage" == "supabase" ]]; then
    local envfile="$BACKEND_DIR/.env"
    [[ -f "$envfile" ]] || fail "No existe backend/.env (copiá backend/.env.example y completalo)."
    if grep -qE '^AAM_DATABASE_URL=.*(PROJECT_REF|PASSWORD|REGION|TU_PASSWORD_ACA|\[YOUR-PASSWORD\])' "$envfile"; then
      fail "Completá AAM_DATABASE_URL en backend/.env con los datos de Supabase."
    fi
    info "[0/3] Usando la base de Supabase definida en backend/.env"
  fi

  # Compilar a binario (en vez de 'go run') para poder matar el proceso limpio al salir
  local bin="$BACKEND_DIR/bin/aam-server"
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) bin="$bin.exe" ;; esac

  info "[1/3] Compilando backend Go..."
  (cd "$BACKEND_DIR" && go build -o "$bin" ./cmd/aam-server)

  stop_previous_backend

  info "[2/3] Iniciando backend en http://localhost:$PORT ..."
  trap cleanup EXIT INT TERM
  (
    cd "$BACKEND_DIR"
    export AAM_PORT="$PORT"
    if [[ "$storage" != "supabase" ]]; then
      # Modos locales: forzamos config de desarrollo. En modo supabase manda backend/.env
      export AAM_STORAGE="$storage"
      export AAM_DATABASE_URL="$db_url"
      export AAM_AUTO_MIGRATE="true"
      export AAM_SEED_DEMO="true"
    fi
    exec "$bin"
  ) &
  BACKEND_PID=$!
  wait_for_backend

  info "[3/3] Lanzando Flutter Web en Chrome (API: http://localhost:$PORT) ..."
  (cd "$FRONTEND_DIR" && flutter run -d chrome --dart-define="AAM_API_URL=http://localhost:$PORT")
}

cmd_docker() {
  need docker
  echo -e "${c_cyan}=== AAM - Docker Compose ===${c_off}"
  info "Web: http://localhost:8080   API: http://localhost:8000"
  cd "$ROOT" && docker compose up --build "$@"
}

cmd_migrate() {
  need go
  (cd "$BACKEND_DIR" && go run ./cmd/aam-migrate "$@")
}

cmd_stop() {
  need docker
  cd "$ROOT" && docker compose down
}

case "${1:-}" in
  run)    shift; cmd_run "$@" ;;
  docker) shift; cmd_docker "$@" ;;
  stop)   shift; cmd_stop ;;
  migrate) shift; cmd_migrate "$@" ;;
  ""|-h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
