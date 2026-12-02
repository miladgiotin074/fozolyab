#!/usr/bin/env bash
set -euo pipefail

#############################################
# Fozolyab — server installer
# Preferred with AssanKar: same domain + /fozolyab path
#############################################

APP_NAME="fozolyab"
REPO_URL="${REPO_URL:-https://github.com/miladgiotin074/fozolyab.git}"
INSTALL_DIR="${INSTALL_DIR:-/opt/fozolyab}"
NODE_MAJOR_MIN=18
SERVICE_NAME="fozolyab-bot"
PATH_PREFIX="${PATH_PREFIX:-/fozolyab}"
NGINX_AVAILABLE="/etc/nginx/sites-available/${APP_NAME}"
NGINX_ENABLED="/etc/nginx/sites-enabled/${APP_NAME}"
NGINX_SNIPPET="/etc/nginx/snippets/fozolyab.conf"
ASSANKAR_NGINX="/etc/nginx/sites-available/assankar"
ASSANKAR_ENV="/opt/assankar/.env.production"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

HAS_ASSANKAR=0
DEPLOY_MODE="${DEPLOY_MODE:-}"
DOMAIN="${DOMAIN:-}"
EMAIL="${EMAIL:-}"
BOT_TOKEN="${BOT_TOKEN:-}"
WEBAPP_URL="${WEBAPP_URL:-}"
BASE_PATH="/"

info() { echo -e "${CYAN}->${NC} $*"; }
ok() { echo -e "${GREEN}OK${NC} $*"; }
warn() { echo -e "${YELLOW}!${NC} $*"; }
err() { echo -e "${RED}ERR${NC} $*" >&2; }

# Works with both "./install.sh" and "curl ... | bash"
ask() {
  local prompt="$1"
  local __reply=""
  if [[ -r /dev/tty ]]; then
    # shellcheck disable=SC2162
    read -r -p "${prompt}" __reply </dev/tty || true
  else
    read -r -p "${prompt}" __reply || true
  fi
  printf '%s' "${__reply}"
}

normalize_domain() {
  local value="${1:-}"
  value="${value,,}"
  value="${value#http://}"
  value="${value#https://}"
  value="${value%%/*}"
  value="${value%%:*}"
  value="${value#www.}"
  echo "${value}"
}

normalize_path() {
  local value="${1:-/fozolyab}"
  [[ "${value}" == /* ]] || value="/${value}"
  value="${value%/}"
  [[ -n "${value}" ]] || value="/fozolyab"
  echo "${value}"
}

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    err "Run this script as root."
    echo "Example: sudo bash install.sh"
    exit 1
  fi
}

detect_os() {
  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    OS_ID="${ID:-}"
  else
    err "Unsupported OS. Ubuntu/Debian only."
    exit 1
  fi

  case "${OS_ID}" in
    ubuntu|debian) ok "OS: ${PRETTY_NAME:-$OS_ID}" ;;
    *)
      err "Ubuntu/Debian only (got: ${OS_ID})."
      exit 1
      ;;
  esac
}

get_assankar_domain() {
  if [[ -f "${ASSANKAR_ENV}" ]]; then
    local site
    site="$(grep -E '^NEXT_PUBLIC_SITE_URL=' "${ASSANKAR_ENV}" | head -n 1 | cut -d= -f2- || true)"
    normalize_domain "${site}"
    return
  fi

  if [[ -f "${ASSANKAR_NGINX}" ]]; then
    awk '
      /server_name/ {
        for (i = 1; i <= NF; i++) {
          gsub(/;/, "", $i)
          if ($i != "server_name" && $i !~ /^_/) {
            gsub(/^www\./, "", $i)
            print $i
            exit
          }
        }
      }
    ' "${ASSANKAR_NGINX}"
  fi
}

detect_neighbors() {
  echo
  info "Checking other apps on this server..."

  if [[ -d /opt/assankar ]] || [[ -f "${ASSANKAR_NGINX}" ]] || systemctl list-unit-files 2>/dev/null | grep -q '^assankar\.service'; then
    HAS_ASSANKAR=1
    ASSANKAR_DOMAIN="$(get_assankar_domain || true)"
    ok "AssanKar found."
    if [[ -n "${ASSANKAR_DOMAIN:-}" ]]; then
      ok "AssanKar domain: ${ASSANKAR_DOMAIN}"
    fi
    warn "No extra domain needed. Fozolyab can use this path:"
    echo "    https://${ASSANKAR_DOMAIN:-YOUR_DOMAIN}${PATH_PREFIX}/"
  else
    HAS_ASSANKAR=0
    info "AssanKar not found. Will install with a separate domain."
  fi
}

domain_already_used() {
  local domain="$1"
  local file
  shopt -s nullglob
  for file in /etc/nginx/sites-enabled/* /etc/nginx/sites-available/*; do
    local base
    base="$(basename "${file}")"
    [[ "${base}" == "${APP_NAME}" ]] && continue
    if grep -Eq "server_name[[:space:]].*[[:space:]]${domain}([[:space:;]]|$)" "${file}" \
      || grep -Eq "server_name[[:space:]]+${domain}([[:space:;]]|$)" "${file}"; then
      echo "${base}"
      return 0
    fi
  done
  shopt -u nullglob
  return 1
}

load_existing_env() {
  if [[ -f "${INSTALL_DIR}/bot/.env" ]]; then
    # shellcheck disable=SC1090
    set -a
    # shellcheck disable=SC1091
    source "${INSTALL_DIR}/bot/.env"
    set +a
  fi
}

prompt_inputs() {
  load_existing_env

  echo
  echo "========================================"
  echo "   Fozolyab installer"
  echo "========================================"
  echo

  if [[ "${HAS_ASSANKAR}" -eq 1 ]]; then
    if [[ -z "${DEPLOY_MODE}" ]]; then
      echo "No spare domain? Choose option 1:"
      echo "  1) Same AssanKar domain path  ->  https://${ASSANKAR_DOMAIN:-domain}${PATH_PREFIX}/"
      echo "  2) Separate domain/subdomain"
      mode_input="$(ask "Choice [1]: ")"
      case "${mode_input:-1}" in
        2) DEPLOY_MODE="domain" ;;
        *) DEPLOY_MODE="path" ;;
      esac
    fi
  else
    DEPLOY_MODE="domain"
  fi

  if [[ -z "${BOT_TOKEN}" ]]; then
    BOT_TOKEN="$(ask "Bot token (BOT_TOKEN): ")"
  else
    BOT_TOKEN_INPUT="$(ask "Bot token exists. Press Enter to keep it, or paste a new one: ")"
    BOT_TOKEN="${BOT_TOKEN_INPUT:-$BOT_TOKEN}"
  fi

  if [[ -z "${BOT_TOKEN}" ]]; then
    err "BOT_TOKEN is required."
    exit 1
  fi

  if [[ "${DEPLOY_MODE}" == "path" ]]; then
    DOMAIN="$(normalize_domain "${DOMAIN:-${ASSANKAR_DOMAIN:-}}")"
    if [[ -z "${DOMAIN}" ]]; then
      DOMAIN_INPUT="$(ask "AssanKar domain without https: ")"
      DOMAIN="$(normalize_domain "${DOMAIN_INPUT}")"
    fi
    if [[ -z "${DOMAIN}" ]]; then
      err "AssanKar domain not found."
      exit 1
    fi

    PATH_PREFIX="$(normalize_path "${PATH_PREFIX}")"
    BASE_PATH="${PATH_PREFIX}/"
    WEBAPP_URL="https://${DOMAIN}${PATH_PREFIX}/"
    EMAIL="${EMAIL:-admin@${DOMAIN}}"
    ok "Mode: shared path on AssanKar domain"
    ok "Mini App URL: ${WEBAPP_URL}"
    return
  fi

  if [[ -z "${DOMAIN}" && -n "${WEBAPP_URL}" ]]; then
    DOMAIN="$(normalize_domain "${WEBAPP_URL}")"
  fi

  if [[ -z "${DOMAIN}" ]]; then
    DOMAIN_INPUT="$(ask "Fozolyab domain without https: ")"
    DOMAIN="$(normalize_domain "${DOMAIN_INPUT}")"
  else
    DOMAIN_INPUT="$(ask "Fozolyab domain [${DOMAIN}]: ")"
    DOMAIN="$(normalize_domain "${DOMAIN_INPUT:-$DOMAIN}")"
  fi

  if [[ -z "${EMAIL}" ]]; then
    EMAIL="$(ask "Email for SSL: ")"
  else
    EMAIL_INPUT="$(ask "Email for SSL [${EMAIL}]: ")"
    EMAIL="${EMAIL_INPUT:-$EMAIL}"
  fi

  if [[ -z "${DOMAIN}" || -z "${EMAIL}" ]]; then
    err "Domain and email are required for separate-domain mode."
    exit 1
  fi

  local conflict
  if conflict="$(domain_already_used "${DOMAIN}")"; then
    err "Domain '${DOMAIN}' is already used by Nginx site '${conflict}'."
    err "If you have no spare domain, rerun and choose option 1 (/fozolyab path)."
    exit 1
  fi

  BASE_PATH="/"
  PATH_PREFIX=""
  WEBAPP_URL="https://${DOMAIN}"
  ok "Mode: separate domain"
  ok "Mini App URL: ${WEBAPP_URL}"
}

install_system_packages() {
  info "Installing/updating system packages..."
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    git \
    nginx \
    ufw \
    rsync \
    python3 \
    python3-venv \
    certbot \
    python3-certbot-nginx
  ok "System packages ready"
}

node_major_version() {
  node -v 2>/dev/null | sed 's/^v//' | cut -d. -f1
}

install_node() {
  if command -v node >/dev/null 2>&1; then
    local major
    major="$(node_major_version || echo 0)"
    if [[ "${major}" -ge "${NODE_MAJOR_MIN}" ]]; then
      ok "Using existing Node.js: $(node -v)"
      return
    fi
    warn "Node.js is too old ($(node -v)). Need ${NODE_MAJOR_MIN}+."
  fi

  info "Installing Node.js ${NODE_MAJOR_MIN}.x..."
  curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR_MIN}.x" | bash -
  apt-get install -y nodejs
  ok "Node.js installed: $(node -v)"

  if ! command -v npm >/dev/null 2>&1; then
    err "npm not found."
    exit 1
  fi
}

fetch_project() {
  info "Preparing source in ${INSTALL_DIR}..."
  mkdir -p "$(dirname "${INSTALL_DIR}")"

  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

  if [[ -f "${script_dir}/bot/index.js" && -f "${script_dir}/miniapp/package.json" ]]; then
    info "Running from repo — syncing to ${INSTALL_DIR}"
    mkdir -p "${INSTALL_DIR}"
    rsync -a --delete \
      --exclude '.git' \
      --exclude 'node_modules' \
      --exclude 'miniapp/node_modules' \
      --exclude 'bot/node_modules' \
      --exclude 'miniapp/dist' \
      --exclude 'bot/.env' \
      "${script_dir}/" "${INSTALL_DIR}/"
  else
    if [[ -d "${INSTALL_DIR}/.git" ]]; then
      info "Updating existing repo..."
      git -C "${INSTALL_DIR}" fetch --all --prune
      git -C "${INSTALL_DIR}" reset --hard origin/main || git -C "${INSTALL_DIR}" reset --hard origin/master
    else
      info "Cloning from GitHub..."
      rm -rf "${INSTALL_DIR}"
      git clone "${REPO_URL}" "${INSTALL_DIR}"
    fi
  fi

  cd "${INSTALL_DIR}"
  ok "Source ready"
}

install_app_deps() {
  info "Installing bot and mini app dependencies..."
  npm install --prefix bot --omit=dev
  npm install --prefix miniapp
  ok "npm install done"
}

build_miniapp() {
  info "Building mini app with base=${BASE_PATH} ..."
  VITE_BASE_PATH="${BASE_PATH}" npm run build --prefix miniapp
  if [[ ! -f miniapp/dist/index.html ]]; then
    err "Mini app build failed."
    exit 1
  fi
  ok "Mini app built"
}

write_env() {
  info "Writing bot env file..."
  mkdir -p "${INSTALL_DIR}/bot"
  cat > "${INSTALL_DIR}/bot/.env" <<EOF
BOT_TOKEN=${BOT_TOKEN}
WEBAPP_URL=${WEBAPP_URL}
DEPLOY_MODE=${DEPLOY_MODE}
DOMAIN=${DOMAIN}
BASE_PATH=${BASE_PATH}
PATH_PREFIX=${PATH_PREFIX}
EMAIL=${EMAIL}
EOF
  chmod 600 "${INSTALL_DIR}/bot/.env"
  ok "bot/.env saved"
}

configure_firewall() {
  info "Opening shared web ports..."
  ufw allow OpenSSH >/dev/null 2>&1 || true
  ufw allow 'Nginx Full' >/dev/null 2>&1 || true
  ufw allow 80/tcp >/dev/null 2>&1 || true
  ufw allow 443/tcp >/dev/null 2>&1 || true
  if ! ufw status 2>/dev/null | grep -qi 'Status: active'; then
    ufw --force enable >/dev/null 2>&1 || true
  fi
  ok "Firewall ready for 80/443"
}

disable_standalone_site() {
  rm -f "${NGINX_ENABLED}"
}

write_path_nginx() {
  info "Attaching Fozolyab to AssanKar Nginx at ${PATH_PREFIX}/ ..."
  mkdir -p /etc/nginx/snippets

  cat > "${NGINX_SNIPPET}" <<EOF
# Managed by Fozolyab installer — do not delete if you keep both apps
location = ${PATH_PREFIX} {
    return 301 ${PATH_PREFIX}/;
}

location ^~ ${PATH_PREFIX}/ {
    alias ${INSTALL_DIR}/miniapp/dist/;
    index index.html;
    try_files \$uri \$uri/ ${PATH_PREFIX}/index.html;
}
EOF

  if [[ ! -f "${ASSANKAR_NGINX}" ]]; then
    err "AssanKar Nginx config not found: ${ASSANKAR_NGINX}"
    exit 1
  fi

  ASSANKAR_NGINX="${ASSANKAR_NGINX}" NGINX_SNIPPET="${NGINX_SNIPPET}" python3 - <<'PY'
from pathlib import Path
import os
import re

nginx_file = Path(os.environ["ASSANKAR_NGINX"])
snippet = os.environ["NGINX_SNIPPET"]
include_line = f"    include {snippet};"
text = nginx_file.read_text()

if snippet in text or "snippets/fozolyab.conf" in text:
    pass
else:
    def inject(match: re.Match[str]) -> str:
        return match.group(0) + "\n" + include_line

    text = re.sub(r"server\s*\{", inject, text)
    nginx_file.write_text(text)

print("include ready")
PY

  disable_standalone_site
  nginx -t
  systemctl enable nginx >/dev/null 2>&1 || true
  systemctl reload nginx
  ok "Mini app served at https://${DOMAIN}${PATH_PREFIX}/ (reuses AssanKar SSL)"
}

write_domain_nginx() {
  info "Creating separate Nginx site for Fozolyab..."
  mkdir -p /var/www/certbot

  if [[ -f "${NGINX_AVAILABLE}" ]] && grep -q "ssl_certificate" "${NGINX_AVAILABLE}"; then
    sed -i "s|root .*/miniapp/dist;|root ${INSTALL_DIR}/miniapp/dist;|g" "${NGINX_AVAILABLE}" || true
  else
    cat > "${NGINX_AVAILABLE}" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    location / {
        root ${INSTALL_DIR}/miniapp/dist;
        index index.html;
        try_files \$uri \$uri/ /index.html;
    }
}
EOF
  fi

  ln -sfn "${NGINX_AVAILABLE}" "${NGINX_ENABLED}"
  rm -f /etc/nginx/sites-enabled/default
  nginx -t
  systemctl enable nginx >/dev/null 2>&1 || true
  systemctl reload nginx
  ok "Separate Nginx site ready"
}

obtain_ssl() {
  info "Requesting/renewing SSL for Fozolyab domain..."
  certbot --nginx \
    --cert-name "${APP_NAME}-${DOMAIN}" \
    -d "${DOMAIN}" \
    --non-interactive \
    --agree-tos \
    -m "${EMAIL}" \
    --redirect \
    --keep-until-expiring
  systemctl enable certbot.timer >/dev/null 2>&1 || true
  ok "SSL active for ${DOMAIN}"
}

ensure_nginx_spa_root() {
  local conf="${NGINX_AVAILABLE}"
  [[ -f "${conf}" ]] || return 0

  if ! grep -q "${INSTALL_DIR}/miniapp/dist" "${conf}"; then
    sed -i "s|root /var/www/html;|root ${INSTALL_DIR}/miniapp/dist;|g" "${conf}" || true
  fi

  nginx -t
  systemctl reload nginx
}

configure_web() {
  if [[ "${DEPLOY_MODE}" == "path" ]]; then
    write_path_nginx
  else
    write_domain_nginx
    obtain_ssl
    ensure_nginx_spa_root
  fi
}

node_bin() {
  command -v node
}

write_systemd_service() {
  info "Registering systemd service for Fozolyab bot..."
  local node_path
  node_path="$(node_bin)"

  cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=Fozolyab Telegram Bot
After=network.target

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}/bot
EnvironmentFile=${INSTALL_DIR}/bot/.env
ExecStart=${node_path} index.js
Restart=always
RestartSec=3
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
EOF

  systemctl daemon-reload
  systemctl enable "${SERVICE_NAME}"
  systemctl restart "${SERVICE_NAME}"
  systemctl is-active --quiet "${SERVICE_NAME}"
  ok "Service ${SERVICE_NAME} is active"
}

cleanup_legacy_pm2() {
  if command -v pm2 >/dev/null 2>&1; then
    if pm2 describe fozolyab-bot >/dev/null 2>&1; then
      warn "Legacy PM2 process found; migrating to systemd."
      pm2 delete fozolyab-bot >/dev/null 2>&1 || true
      pm2 save >/dev/null 2>&1 || true
    fi
  fi
}

print_summary() {
  echo
  echo "========================================"
  echo -e "${GREEN}Fozolyab install complete${NC}"
  echo "========================================"
  echo "Mini App:   ${WEBAPP_URL}"
  echo "Mode:       ${DEPLOY_MODE}"
  echo "Install:    ${INSTALL_DIR}"
  echo "Bot status: systemctl status ${SERVICE_NAME}"
  echo "Bot logs:   journalctl -u ${SERVICE_NAME} -f"
  echo
  if [[ "${DEPLOY_MODE}" == "path" ]]; then
    ok "Installed on AssanKar domain path (no new domain)."
    warn "If AssanKar update breaks /fozolyab, rerun this installer."
  fi
  warn "Set BotFather menu button exactly to:"
  echo "  ${WEBAPP_URL}"
  echo
}

main() {
  require_root
  detect_os
  detect_neighbors
  prompt_inputs
  install_system_packages
  install_node
  fetch_project
  install_app_deps
  build_miniapp
  write_env
  configure_firewall
  configure_web
  cleanup_legacy_pm2
  write_systemd_service
  print_summary
}

main "$@"
