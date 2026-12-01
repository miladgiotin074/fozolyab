#!/usr/bin/env bash
set -euo pipefail

#############################################
# فضول‌یاب — نصب و راه‌اندازی خودکار روی سرور
#############################################

APP_NAME="fozolyab"
REPO_URL="${REPO_URL:-https://github.com/miladgiotin074/fozolyab.git}"
INSTALL_DIR="${INSTALL_DIR:-/opt/fozolyab}"
NODE_MAJOR="${NODE_MAJOR:-20}"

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

prompt_inputs() {
  echo
  echo "========================================"
  echo "   نصب خودکار ربات فضول‌یاب"
  echo "========================================"
  echo
  warn "قبل از ادامه این‌ها را آماده داشته باش:"
  echo "  1) دامنه (مثلاً app.example.com) که A record آن به IP همین سرور اشاره کند"
  echo "  2) توکن ربات از @BotFather"
  echo "  3) ایمیل برای گواهی SSL (Let's Encrypt)"
  echo

  if [[ -z "${DOMAIN:-}" ]]; then
    read -r -p "دامنه مینی‌اپ (بدون https): " DOMAIN
  fi
  DOMAIN="${DOMAIN,,}"
  DOMAIN="${DOMAIN#http://}"
  DOMAIN="${DOMAIN#https://}"
  DOMAIN="${DOMAIN%%/*}"

  if [[ -z "${EMAIL:-}" ]]; then
    read -r -p "ایمیل برای SSL: " EMAIL
  fi

  if [[ -z "${BOT_TOKEN:-}" ]]; then
    read -r -p "توکن ربات (BOT_TOKEN): " BOT_TOKEN
  fi

  if [[ -z "${DOMAIN}" || -z "${EMAIL}" || -z "${BOT_TOKEN}" ]]; then
    err "دامنه، ایمیل و توکن ربات الزامی هستند."
    exit 1
  fi

  WEBAPP_URL="https://${DOMAIN}"
  ok "دامنه: ${DOMAIN}"
  ok "آدرس مینی‌اپ: ${WEBAPP_URL}"
}

install_system_packages() {
  info "به‌روزرسانی پکیج‌ها و نصب وابستگی‌های سیستم..."
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    git \
    nginx \
    ufw \
    python3 \
    python3-venv \
    certbot \
    python3-certbot-nginx
  ok "پکیج‌های سیستم نصب شدند"
}

install_node() {
  if command -v node >/dev/null 2>&1; then
    local current
    current="$(node -v | sed 's/^v//')"
    ok "Node.js از قبل نصب است: v${current}"
  else
    info "نصب Node.js ${NODE_MAJOR}..."
    curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash -
    apt-get install -y nodejs
    ok "Node.js نصب شد: $(node -v)"
  fi

  if ! command -v npm >/dev/null 2>&1; then
    err "npm پیدا نشد."
    exit 1
  fi
}

install_pm2() {
  if command -v pm2 >/dev/null 2>&1; then
    ok "PM2 از قبل نصب است"
  else
    info "نصب PM2..."
    npm install -g pm2
    ok "PM2 نصب شد"
  fi
}

fetch_project() {
  info "آماده‌سازی سورس پروژه در ${INSTALL_DIR}..."
  mkdir -p "$(dirname "${INSTALL_DIR}")"

  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

  if [[ -f "${script_dir}/bot/index.js" && -f "${script_dir}/miniapp/package.json" ]]; then
    info "اجرا از داخل ریپو — کپی به ${INSTALL_DIR}"
    mkdir -p "${INSTALL_DIR}"
    rsync -a --delete \
      --exclude '.git' \
      --exclude 'node_modules' \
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
  npm install --prefix bot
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
  cat > bot/.env <<EOF
BOT_TOKEN=${BOT_TOKEN}
WEBAPP_URL=${WEBAPP_URL}
EOF
  chmod 600 bot/.env
  ok "bot/.env ساخته شد"
}

configure_firewall() {
  info "تنظیم فایروال (UFW)..."
  ufw allow OpenSSH >/dev/null 2>&1 || true
  ufw allow 'Nginx Full' >/dev/null 2>&1 || true
  ufw allow 80/tcp >/dev/null 2>&1 || true
  ufw allow 443/tcp >/dev/null 2>&1 || true
  ufw --force enable >/dev/null 2>&1 || true
  ok "پورت‌های 80/443 باز شدند"
}

configure_nginx_http_only() {
  info "پیکربندی موقت Nginx برای صدور SSL..."
  mkdir -p /var/www/certbot

  cat > "/etc/nginx/sites-available/${APP_NAME}" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    location / {
        root ${INSTALL_DIR}/miniapp/dist;
        try_files \$uri \$uri/ /index.html;
    }
}
EOF

  ln -sfn "/etc/nginx/sites-available/${APP_NAME}" "/etc/nginx/sites-enabled/${APP_NAME}"
  rm -f /etc/nginx/sites-enabled/default
  nginx -t
  systemctl enable nginx
  systemctl restart nginx
  ok "Nginx روی پورت 80 آماده است"
}

obtain_ssl() {
  info "دریافت گواهی SSL از Let's Encrypt..."
  certbot --nginx \
    -d "${DOMAIN}" \
    --non-interactive \
    --agree-tos \
    -m "${EMAIL}" \
    --redirect

  systemctl enable certbot.timer >/dev/null 2>&1 || true
  ok "SSL فعال شد و تمدید خودکار تنظیم شد"
}

harden_nginx_after_ssl() {
  info "نهایی‌سازی کانفیگ Nginx برای مینی‌اپ..."
  local conf="/etc/nginx/sites-available/${APP_NAME}"

  if [[ -f "${conf}" ]]; then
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
        text = text.replace(old, new, 1)
        path.write_text(text)
PY
    fi
  fi

  nginx -t
  systemctl reload nginx
  ok "Nginx نهایی شد"
}

start_bot_service() {
  info "اجرای دائمی ربات با PM2..."
  cd "${INSTALL_DIR}"
  pm2 delete fozolyab-bot >/dev/null 2>&1 || true
  pm2 start ecosystem.config.cjs
  pm2 save
  pm2 startup systemd -u root --hp /root >/dev/null
  ok "ربات با PM2 بالا آمد و روی ریبوت سرور هم اجرا می‌ماند"
}

print_summary() {
  echo
  echo "========================================"
  echo -e "${GREEN}نصب فضول‌یاب کامل شد!${NC}"
  echo "========================================"
  echo "مینی‌اپ:   ${WEBAPP_URL}"
  echo "مسیر نصب: ${INSTALL_DIR}"
  echo "وضعیت ربات: pm2 status"
  echo "لاگ ربات:   pm2 logs fozolyab-bot"
  echo
  warn "در BotFather این کارها را انجام بده:"
  echo "  1) /setmenubutton  → آدرس: ${WEBAPP_URL}"
  echo "  2) یا از دکمه داخل /start استفاده کن"
  echo
  echo "دستورات مفید:"
  echo "  pm2 restart fozolyab-bot"
  echo "  pm2 logs fozolyab-bot"
  echo "  cd ${INSTALL_DIR} && git pull && sudo bash install.sh"
  echo
}

main() {
  require_root
  detect_os
  prompt_inputs
  install_system_packages
  install_node
  install_pm2

  # rsync ممکن است روی بعضی ایمیج‌ها نباشد
  if ! command -v rsync >/dev/null 2>&1; then
    apt-get install -y rsync
  fi

  fetch_project
  install_app_deps
  build_miniapp
  write_env
  configure_firewall
  configure_nginx_http_only
  obtain_ssl
  harden_nginx_after_ssl
  start_bot_service
  print_summary
}

main "$@"
