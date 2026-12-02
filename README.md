# فضول‌یاب 👀

ربات تلگرام سرگرمی با مینی‌اپ React + Tailwind که می‌گه کدوم‌یک از ۳ مخاطب «پروفایلت رو چک می‌کنه» — نتیجه کاملاً **رندوم** و فقط برای فان است.

## نصب یک‌خطی روی سرور (پیشنهادی)

روی Ubuntu/Debian با دسترسی root:

Recommended (avoids raw CDN cache):

```bash
git clone https://github.com/miladgiotin074/fozolyab.git /tmp/fozolyab
cd /tmp/fozolyab
sudo bash install.sh
```

One-liner (if raw looks old, use clone instead):

```bash
curl -fsSL https://raw.githubusercontent.com/miladgiotin074/fozolyab/main/install.sh | sudo bash
```

اسکریپت به‌صورت خودکار این کارها را انجام می‌دهد:

- نصب Node.js (فقط اگر نبود)، Nginx، Certbot، Git
- کلون/آپدیت پروژه در `/opt/fozolyab`
- اگر آسان‌کار باشد: نصب روی مسیر `/fozolyab` همان دامنه (بدون دامنه جدید)
- گرفتن `BOT_TOKEN` و بیلد مینی‌اپ
- اجرای دائمی ربات با `systemd`

### نصب کنار آسان‌کار بدون دامنه جدید

اگر آسان‌کار روی سرور است و دامنه جدا نداری، گزینه پیش‌فرض نصب این است:

`https://YOUR_ASSANKAR_DOMAIN/fozolyab/`

| مورد | آسان‌کار | فضول‌یاب |
|------|----------|----------|
| مسیر | `/opt/assankar` | `/opt/fozolyab` |
| وب | دامنه اصلی | **همان دامنه** + مسیر `/fozolyab/` |
| Nginx | `sites-available/assankar` | `snippets/fozolyab.conf` |
| سرویس | `assankar.service` | `fozolyab-bot.service` |
| SSL | گواهی آسان‌کار | همان SSL |

اگر دامنه/ساب‌دامین جدا هم داشته باشی، موقع نصب گزینه ۲ را بزن.

### پیش‌نیاز قبل از نصب

1. آسان‌کار از قبل روی سرور بالا باشد **یا** یک دامنه جدا داشته باشی
2. توکن ربات از [@BotFather](https://t.me/BotFather)
3. پورت‌های `80` و `443` روی سرور باز باشند

### بعد از نصب

در BotFather منوی بات را روی آدرس مینی‌اپ تنظیم کن:

```text
https://YOUR_ASSANKAR_DOMAIN/fozolyab/
```

دستورات مفید:

```bash
systemctl status fozolyab-bot
journalctl -u fozolyab-bot -f
systemctl restart fozolyab-bot
```

## ساختار پروژه

```text
Fozolyab/
├── bot/           # ربات تلگرام (Telegraf)
├── miniapp/       # مینی‌اپ (React + Vite + Tailwind)
├── deploy/        # قالب Nginx و systemd
└── install.sh     # نصب خودکار روی سرور (کنار پروژه‌های دیگر)
```

## توسعه لوکال

### ربات

```bash
cd bot
cp .env.example .env
# BOT_TOKEN و WEBAPP_URL را پر کن
npm install
npm run dev
```

### مینی‌اپ

```bash
cd miniapp
npm install
npm run dev
```

برای تست داخل تلگرام، مینی‌اپ باید روی HTTPS باشد (مثلاً با cloudflared).

## متغیرهای محیطی ربات

```env
BOT_TOKEN=123456:ABC...
WEBAPP_URL=https://your-domain.com/fozolyab/
```

## جریان کاربر

1. `/start` → پیام خوش‌آمد + دکمه مینی‌اپ
2. وارد کردن ۳ اسم
3. انیمیشن اسکن فان
4. انتخاب تصادفی یکی از اسم‌ها
5. یادآوری که نتیجه شانسی و فقط سرگرمی است

## لایسنس

MIT
