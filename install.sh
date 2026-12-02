#!/usr/bin/env bash
set -euo pipefail

#############################################
# فضول‌یاب — نصب روی سرور
# حالت پیشنهادی کنار آسان‌کار: همان دامنه + مسیر /fozolyab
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

info() { echo -e "${CYAN}➜${NC} $*"; }
ok() { echo -e "${GREEN}✔${NC} $*"; }
warn() { echo -e "${YELLOW}!${NC} $*"; }
err() { echo -e "${RED}✖${NC} $*" >&2; }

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
    err "این اسکریپت باید با دسترسی root اجرا شود."
    echo "مثال: sudo bash install.sh"
    exit 1
  fi
}

detect_os() {
  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    OS_ID="${ID:-}"
  else
    err "سیستم‌عامل پشتیبانی‌نشده است. فقط Ubuntu/Debian پشتیبانی می‌شود."
    exit 1
  fi

  case "${OS_ID}" in
    ubuntu|debian) ok "سیستم‌عامل: ${PRETTY_NAME:-$OS_ID}" ;;
    *)
      err "فقط Ubuntu/Debian پشتیبانی می‌شود (فعلاً: ${OS_ID})."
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
  info "بررسی پروژه‌های موجود روی همین سرور..."

  if [[ -d /opt/assankar ]] || [[ -f "${ASSANKAR_NGINX}" ]] || systemctl list-unit-files 2>/dev/null | grep -q '^assankar\.service'; then
    HAS_ASSANKAR=1
    ASSANKAR_DOMAIN="$(get_assankar_domain || true)"
    ok "آسان‌کار پیدا شد."
    if [[ -n "${ASSANKAR_DOMAIN:-}" ]]; then
      ok "دامنه آسان‌کار: ${ASSANKAR_DOMAIN}"
    fi
    warn "اگر دامنه جدا نداری، فضول‌یاب روی مسیر همان دامنه نصب می‌شود:"
    echo "    https://${ASSANKAR_DOMAIN:-YOUR_DOMAIN}${PATH_PREFIX}/"
  else
    HAS_ASSANKAR=0
    info "آسان‌کار پیدا نشد؛ نصب با دامنه مستقل."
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
  echo "   نصب فضول‌یاب"
  echo "========================================"
  echo

  if [[ "${HAS_ASSANKAR}" -eq 1 ]]; then
    if [[ -z "${DEPLOY_MODE}" ]]; then
      echo "دامنه جدا نداری؟ گزینه ۱ را بزن:"
      echo "  1) روی مسیر همان دامنه آسان‌کار  →  https://${ASSANKAR_DOMAIN:-domain}${PATH_PREFIX}/"
      echo "  2) دامنه/ساب‌دامین جدا"
      read -r -p "انتخاب [1]: " mode_input
      case "${mode_input:-1}" in
        2) DEPLOY_MODE="domain" ;;
        *) DEPLOY_MODE="path" ;;
      esac
    fi
  else
    DEPLOY_MODE="domain"
  fi

  if [[ -z "${BOT_TOKEN}" ]]; then
    read -r -p "توکن ربات (BOT_TOKEN): " BOT_TOKEN
  else
    read -r -p "توکن ربات موجود است. Enter برای حفظ / یا توکن جدید: " BOT_TOKEN_INPUT
    BOT_TOKEN="${BOT_TOKEN_INPUT:-$BOT_TOKEN}"
  fi

  if [[ -z "${BOT_TOKEN}" ]]; then
    err "توکن ربات الزامی است."
    exit 1
  fi

  if [[ "${DEPLOY_MODE}" == "path" ]]; then
    DOMAIN="$(normalize_domain "${DOMAIN:-${ASSANKAR_DOMAIN:-}}")"
    if [[ -z "${DOMAIN}" ]]; then
      read -r -p "دامنه آسان‌کار (بدون https): " DOMAIN
      DOMAIN="$(normalize_domain "${DOMAIN}")"
    fi
    if [[ -z "${DOMAIN}" ]]; then
      err "دامنه آسان‌کار پیدا نشد."
      exit 1
    fi

    PATH_PREFIX="$(normalize_path "${PATH_PREFIX}")"
    BASE_PATH="${PATH_PREFIX}/"
    WEBAPP_URL="https://${DOMAIN}${PATH_PREFIX}/"
    EMAIL="${EMAIL:-admin@${DOMAIN}}"
    ok "حالت: مسیر مشترک روی دامنه آسان‌کار"
    ok "آدرس مینی‌اپ: ${WEBAPP_URL}"
    return
  fi

  if [[ -z "${DOMAIN}" && -n "${WEBAPP_URL}" ]]; then
    DOMAIN="$(normalize_domain "${WEBAPP_URL}")"
  fi

  if [[ -z "${DOMAIN}" ]]; then
    read -r -p "دامنه مینی‌اپ فضول‌یاب (بدون https): " DOMAIN
  else
    read -r -p "دامنه مینی‌اپ فضول‌یاب [${DOMAIN}]: " DOMAIN_INPUT
    DOMAIN="$(normalize_domain "${DOMAIN_INPUT:-$DOMAIN}")"
  fi

  if [[ -z "${EMAIL}" ]]; then
    read -r -p "ایمیل برای SSL: " EMAIL
  else
    read -r -p "ایمیل برای SSL [${EMAIL}]: " EMAIL_INPUT
    EMAIL="${EMAIL_INPUT:-$EMAIL}"
  fi

  if [[ -z "${DOMAIN}" || -z "${EMAIL}" ]]; then
    err "دامنه و ایمیل برای حالت دامنه جدا الزامی هستند."
    exit 1
  fi

  local conflict
  if conflict="$(domain_already_used "${DOMAIN}")"; then
    err "دامنه «${DOMAIN}» الان در سایت Nginx «${conflict}» استفاده می‌شود."
    err "اگر دامنه جدا نداری، اسکریپت را دوباره اجرا کن و گزینه ۱ (مسیر /fozolyab) را بزن."
    exit 1
  fi

  BASE_PATH="/"
  PATH_PREFIX=""
  WEBAPP_URL="https://${DOMAIN}"
  ok "حالت: دامنه جدا"
  ok "آدرس مینی‌اپ: ${WEBAPP_URL}"
}

install_system_packages() {
  info "نصب/به‌روزرسانی وابستگی‌های سیستم..."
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
  ok "پکیج‌های سیستم آماده است"
}

node_major_version() {
  node -v 2>/dev/null | sed 's/^v//' | cut -d. -f1
}

install_node() {
  if command -v node >/dev/null 2>&1; then
    local major
    major="$(node_major_version || echo 0)"
    if [[ "${major}" -ge "${NODE_MAJOR_MIN}" ]]; then
      ok "از Node.js موجود استفاده می‌شود: $(node -v)"
      return
    fi
    warn "Node.js فعلی قدیمی است ($(node -v)). نسخه ${NODE_MAJOR_MIN}+ لازم است."
  fi

  info "نصب Node.js ${NODE_MAJOR_MIN}.x..."
  curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR_MIN}.x" | bash -
  apt-get install -y nodejs
  ok "Node.js نصب شد: $(node -v)"

  if ! command -v npm >/dev/null 2>&1; then
    err "npm پیدا نشد."
    exit 1
  fi
}

fetch_project() {
  info "آماده‌سازی سورس پروژه در ${INSTALL_DIR}..."
  mkdir -p "$(dirname "${INSTALL_DIR}")"

  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

  if [[ -f "${script_dir}/bot/index.js" && -f "${script_dir}/miniapp/package.json" ]]; then
    info "اجرا از داخل ریپو — همگام‌سازی به ${INSTALL_DIR}"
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
      info "به‌روزرسانی ریپوی موجود..."
      git -C "${INSTALL_DIR}" fetch --all --prune
      git -C "${INSTALL_DIR}" reset --hard origin/main || git -C "${INSTALL_DIR}" reset --hard origin/master
    else
      info "کلون از GitHub..."
      rm -rf "${INSTALL_DIR}"
      git clone "${REPO_URL}" "${INSTALL_DIR}"
    fi
  fi

  cd "${INSTALL_DIR}"
  ok "سورس آماده است"
}

install_app_deps() {
  info "نصب وابستگی‌های ربات و مینی‌اپ..."
  npm install --prefix bot --omit=dev
  npm install --prefix miniapp
  ok "npm install انجام شد"
}

build_miniapp() {
  info "بیلد مینی‌اپ با base=${BASE_PATH} ..."
  VITE_BASE_PATH="${BASE_PATH}" npm run build --prefix miniapp
  if [[ ! -f miniapp/dist/index.html ]]; then
    err "بیلد مینی‌اپ شکست خورد."
    exit 1
  fi
  ok "مینی‌اپ بیلد شد"
}

write_env() {
  info "نوشتن فایل تنظیمات ربات..."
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
  ok "bot/.env ساخته/به‌روز شد"
}

configure_firewall() {
  info "باز کردن پورت‌های مشترک وب..."
  ufw allow OpenSSH >/dev/null 2>&1 || true
  ufw allow 'Nginx Full' >/dev/null 2>&1 || true
  ufw allow 80/tcp >/dev/null 2>&1 || true
  ufw allow 443/tcp >/dev/null 2>&1 || true
  if ! ufw status 2>/dev/null | grep -qi 'Status: active'; then
    ufw --force enable >/dev/null 2>&1 || true
  fi
  ok "فایروال برای 80/443 آماده است"
}

disable_standalone_site() {
  rm -f "${NGINX_ENABLED}"
}

write_path_nginx() {
  info "اتصال فضول‌یاب به Nginx آسان‌کار روی مسیر ${PATH_PREFIX}/ ..."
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
    err "کانفیگ Nginx آسان‌کار پیدا نشد: ${ASSANKAR_NGINX}"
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
    # refresh path if an older include exists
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
  ok "مینی‌اپ روی https://${DOMAIN}${PATH_PREFIX}/ سرو می‌شود (SSL همان آسان‌کار)"
}

write_domain_nginx() {
  info "ایجاد سایت Nginx جدا برای فضول‌یاب..."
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
  ok "سایت Nginx دامنه جدا آماده شد"
}

obtain_ssl() {
  info "دریافت/تمدید SSL برای دامنه فضول‌یاب..."
  certbot --nginx \
    --cert-name "${APP_NAME}-${DOMAIN}" \
    -d "${DOMAIN}" \
    --non-interactive \
    --agree-tos \
    -m "${EMAIL}" \
    --redirect \
    --keep-until-expiring
  systemctl enable certbot.timer >/dev/null 2>&1 || true
  ok "SSL برای ${DOMAIN} فعال است"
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
  info "ثبت سرویس systemd جدا برای ربات فضول‌یاب..."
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
  ok "سرویس ${SERVICE_NAME} فعال است"
}

cleanup_legacy_pm2() {
  if command -v pm2 >/dev/null 2>&1; then
    if pm2 describe fozolyab-bot >/dev/null 2>&1; then
      warn "نسخه قدیمی PM2 پیدا شد؛ به systemd منتقل می‌شود."
      pm2 delete fozolyab-bot >/dev/null 2>&1 || true
      pm2 save >/dev/null 2>&1 || true
    fi
  fi
}

print_summary() {
  echo
  echo "========================================"
  echo -e "${GREEN}نصب فضول‌یاب کامل شد!${NC}"
  echo "========================================"
  echo "مینی‌اپ:     ${WEBAPP_URL}"
  echo "حالت نصب:   ${DEPLOY_MODE}"
  echo "مسیر نصب:   ${INSTALL_DIR}"
  echo "سرویس ربات: systemctl status ${SERVICE_NAME}"
  echo "لاگ ربات:   journalctl -u ${SERVICE_NAME} -f"
  echo
  if [[ "${DEPLOY_MODE}" == "path" ]]; then
    ok "بدون دامنه جدید، روی دامنه آسان‌کار نصب شد."
    warn "اگر بعداً آسان‌کار را آپدیت کردی و /fozolyab قطع شد، دوباره همین install.sh را بزن."
  fi
  warn "در BotFather منوی بات را دقیقاً روی این آدرس بگذار:"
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
