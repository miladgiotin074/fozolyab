#!/usr/bin/env bash
set -euo pipefail

#############################################
# فضول‌یاب — نصب کنار پروژه‌های دیگر روی یک سرور
# سازگار با آسان‌کار (/opt/assankar + nginx site assankar)
#############################################

APP_NAME="fozolyab"
REPO_URL="${REPO_URL:-https://github.com/miladgiotin074/fozolyab.git}"
INSTALL_DIR="${INSTALL_DIR:-/opt/fozolyab}"
NODE_MAJOR_MIN=18
SERVICE_NAME="fozolyab-bot"
NGINX_AVAILABLE="/etc/nginx/sites-available/${APP_NAME}"
NGINX_ENABLED="/etc/nginx/sites-enabled/${APP_NAME}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info() { echo -e "${CYAN}➜${NC} $*"; }
ok() { echo -e "${GREEN}✔${NC} $*"; }
warn() { echo -e "${YELLOW}!${NC} $*"; }
err() { echo -e "${RED}✖${NC} $*" >&2; }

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

detect_neighbors() {
  echo
  info "بررسی پروژه‌های موجود روی همین سرور..."

  if [[ -d /opt/assankar ]] || [[ -f /etc/nginx/sites-available/assankar ]] || systemctl list-unit-files 2>/dev/null | grep -q '^assankar\.service'; then
    ok "آسان‌کار پیدا شد — فضول‌یاب کنار آن و بدون دست‌کاری کانفیگش نصب می‌شود."
    warn "برای فضول‌یاب باید یک دامنه/ساب‌دامین جدا استفاده کنی (مثلاً fozol.example.com)."
  else
    info "آسان‌کار پیدا نشد؛ نصب مستقل ادامه پیدا می‌کند."
  fi

  if [[ -d /etc/nginx/sites-enabled ]]; then
    local sites
    sites="$(ls -1 /etc/nginx/sites-enabled 2>/dev/null | tr '\n' ' ' || true)"
    if [[ -n "${sites// /}" ]]; then
      info "سایت‌های فعلی Nginx: ${sites}"
    fi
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
  echo "   نصب فضول‌یاب (سازگار با چند پروژه)"
  echo "========================================"
  echo
  warn "قبل از ادامه:"
  echo "  1) دامنه جدا برای فضول‌یاب (غیر از دامنه آسان‌کار)"
  echo "  2) توکن ربات از @BotFather"
  echo "  3) ایمیل برای گواهی SSL"
  echo

  if [[ -z "${DOMAIN:-}" ]]; then
    if [[ -n "${WEBAPP_URL:-}" ]]; then
      DOMAIN="${WEBAPP_URL#https://}"
      DOMAIN="${DOMAIN#http://}"
      DOMAIN="${DOMAIN%%/*}"
    fi
  fi

  if [[ -z "${DOMAIN:-}" ]]; then
    read -r -p "دامنه مینی‌اپ فضول‌یاب (بدون https): " DOMAIN
  else
    read -r -p "دامنه مینی‌اپ فضول‌یاب [${DOMAIN}]: " DOMAIN_INPUT
    DOMAIN="${DOMAIN_INPUT:-$DOMAIN}"
  fi

  DOMAIN="${DOMAIN,,}"
  DOMAIN="${DOMAIN#http://}"
  DOMAIN="${DOMAIN#https://}"
  DOMAIN="${DOMAIN%%/*}"
  DOMAIN="${DOMAIN%%:*}"

  if [[ -z "${EMAIL:-}" ]]; then
    read -r -p "ایمیل برای SSL: " EMAIL
  else
    read -r -p "ایمیل برای SSL [${EMAIL}]: " EMAIL_INPUT
    EMAIL="${EMAIL_INPUT:-$EMAIL}"
  fi

  if [[ -z "${BOT_TOKEN:-}" ]]; then
    read -r -p "توکن ربات (BOT_TOKEN): " BOT_TOKEN
  else
    read -r -p "توکن ربات موجود است. Enter برای حفظ / یا توکن جدید: " BOT_TOKEN_INPUT
    BOT_TOKEN="${BOT_TOKEN_INPUT:-$BOT_TOKEN}"
  fi

  if [[ -z "${DOMAIN}" || -z "${EMAIL}" || -z "${BOT_TOKEN}" ]]; then
    err "دامنه، ایمیل و توکن ربات الزامی هستند."
    exit 1
  fi

  local conflict
  if conflict="$(domain_already_used "${DOMAIN}")"; then
    err "دامنه «${DOMAIN}» الان در سایت Nginx «${conflict}» استفاده می‌شود."
    err "برای اجرای کنار آسان‌کار/پروژه‌های دیگر، یک ساب‌دامین جدا بده."
    exit 1
  fi

  WEBAPP_URL="https://${DOMAIN}"
  ok "دامنه: ${DOMAIN}"
  ok "آدرس مینی‌اپ: ${WEBAPP_URL}"
}

install_system_packages() {
  info "نصب/به‌روزرسانی وابستگی‌های سیستم (بدون دست‌زدن به سرویس‌های دیگر)..."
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
      ok "از Node.js موجود استفاده می‌شود: $(node -v) (برای هم‌زیستی با پروژه‌های دیگر عوض نمی‌شود)"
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
  info "بیلد مینی‌اپ..."
  npm run build --prefix miniapp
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
EOF
  chmod 600 "${INSTALL_DIR}/bot/.env"
  ok "bot/.env ساخته/به‌روز شد"
}

configure_firewall() {
  info "باز کردن پورت‌های مشترک وب (بدون بستن قوانین فعلی)..."
  ufw allow OpenSSH >/dev/null 2>&1 || true
  ufw allow 'Nginx Full' >/dev/null 2>&1 || true
  ufw allow 80/tcp >/dev/null 2>&1 || true
  ufw allow 443/tcp >/dev/null 2>&1 || true
  if ! ufw status 2>/dev/null | grep -qi 'Status: active'; then
    ufw --force enable >/dev/null 2>&1 || true
  fi
  ok "فایروال برای 80/443 آماده است"
}

write_nginx_site() {
  info "ایجاد/به‌روزرسانی فقط سایت Nginx مخصوص فضول‌یاب..."
  mkdir -p /var/www/certbot

  # اگر قبلاً SSL گرفته شده، کانفیگ certbot را دست نمی‌زنیم؛ فقط مطمئن می‌شویم root درست است.
  if [[ -f "${NGINX_AVAILABLE}" ]] && grep -q "ssl_certificate" "${NGINX_AVAILABLE}"; then
    sed -i "s|root .*/miniapp/dist;|root ${INSTALL_DIR}/miniapp/dist;|g" "${NGINX_AVAILABLE}" || true
    if ! grep -q "${INSTALL_DIR}/miniapp/dist" "${NGINX_AVAILABLE}"; then
      warn "کانفیگ SSL موجود است؛ root مینی‌اپ را دستی چک کن: ${NGINX_AVAILABLE}"
    fi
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
  # reload به‌جای restart تا آسان‌کار و بقیه سایت‌ها قطع نشوند
  systemctl reload nginx
  ok "سایت Nginx فضول‌یاب آماده شد (سایت‌های دیگر دست‌نخورده ماندند)"
}

obtain_ssl() {
  info "دریافت/تمدید SSL فقط برای دامنه فضول‌یاب..."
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

  if ! grep -q "try_files \$uri \$uri/ /index.html;" "${conf}"; then
    APP_NAME="${APP_NAME}" INSTALL_DIR="${INSTALL_DIR}" python3 - <<'PY'
from pathlib import Path
import os

path = Path(f"/etc/nginx/sites-available/{os.environ['APP_NAME']}")
root = f"{os.environ['INSTALL_DIR']}/miniapp/dist"
text = path.read_text()
if "try_files $uri $uri/ /index.html;" not in text:
    old = "location / {\n"
    new = (
        f"root {root};\n"
        "    index index.html;\n"
        "    location / {\n"
        "        try_files $uri $uri/ /index.html;\n"
    )
    if old in text:
        path.write_text(text.replace(old, new, 1))
PY
  fi

  nginx -t
  systemctl reload nginx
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
# کنار سرویس‌هایی مثل assankar بدون وابستگی متقابل اجرا می‌شود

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
  echo "مسیر نصب:   ${INSTALL_DIR}"
  echo "سرویس ربات: systemctl status ${SERVICE_NAME}"
  echo "لاگ ربات:   journalctl -u ${SERVICE_NAME} -f"
  echo
  if [[ -d /opt/assankar ]] || [[ -f /etc/nginx/sites-available/assankar ]]; then
    ok "آسان‌کار دست‌نخورده مانده است (مسیر/سرویس/nginx جدا)."
  fi
  warn "در BotFather منوی بات را روی ${WEBAPP_URL} بگذار."
  echo
  echo "دستورات مفید:"
  echo "  systemctl restart ${SERVICE_NAME}"
  echo "  journalctl -u ${SERVICE_NAME} -f"
  echo "  sudo bash ${INSTALL_DIR}/install.sh"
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
  write_nginx_site
  obtain_ssl
  ensure_nginx_spa_root
  cleanup_legacy_pm2
  write_systemd_service
  print_summary
}

main "$@"
