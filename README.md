# فضول‌یاب 👀

ربات تلگرام سرگرمی با مینی‌اپ React + Tailwind که می‌گه کدوم‌یک از ۳ مخاطب «پروفایلت رو چک می‌کنه» — نتیجه کاملاً **رندوم** و فقط برای فان است.

## نصب یک‌خطی روی سرور (پیشنهادی)

روی Ubuntu/Debian با دسترسی root:

```bash
curl -fsSL https://raw.githubusercontent.com/miladgiotin074/fozolyab/main/install.sh | sudo bash
```

یا کلون و اجرا:

```bash
git clone https://github.com/miladgiotin074/fozolyab.git
cd fozolyab
sudo bash install.sh
```

اسکریپت به‌صورت خودکار این کارها را انجام می‌دهد:

- نصب Node.js (فقط اگر نبود)، Nginx، Certbot، Git
- کلون/آپدیت پروژه در `/opt/fozolyab`
- گرفتن دامنه جدا، ایمیل SSL و `BOT_TOKEN`
- نصب وابستگی‌ها و بیلد مینی‌اپ
- صدور گواهی SSL فقط برای دامنه فضول‌یاب
- سرو مینی‌اپ روی HTTPS با سایت جدا در Nginx
- اجرای دائمی ربات با `systemd` (حتی بعد از ریبوت)

### نصب کنار آسان‌کار روی یک سرور

اگر روی همین سرور پروژه [آسان‌کار](https://github.com/miladgiotin074/assankar) را داری، مشکلی نیست:

| مورد | آسان‌کار | فضول‌یاب |
|------|----------|----------|
| مسیر | `/opt/assankar` | `/opt/fozolyab` |
| Nginx | `sites-available/assankar` | `sites-available/fozolyab` |
| سرویس | `assankar.service` | `fozolyab-bot.service` |
| دامنه | دامنه اصلی‌ات | **ساب‌دامین جدا** مثل `fozol.example.com` |

فقط کافی است برای فضول‌یاب یک دامنه/ساب‌دامین جدا به IP همان سرور بدهی. اسکریپت دامنه تکراری را رد می‌کند و کانفیگ آسان‌کار را دست نمی‌زند.

### پیش‌نیاز قبل از نصب

1. یک دامنه جدا (مثلاً `fozol.example.com`) که A record آن به IP سرور اشاره کند
2. توکن ربات از [@BotFather](https://t.me/BotFather)
3. پورت‌های `80` و `443` روی سرور باز باشند

### بعد از نصب

در BotFather منوی بات را روی آدرس مینی‌اپ تنظیم کن:

```text
https://YOUR_DOMAIN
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
WEBAPP_URL=https://your-domain.com
```

## جریان کاربر

1. `/start` → پیام خوش‌آمد + دکمه مینی‌اپ
2. وارد کردن ۳ اسم
3. انیمیشن اسکن فان
4. انتخاب تصادفی یکی از اسم‌ها
5. یادآوری که نتیجه شانسی و فقط سرگرمی است

## لایسنس

MIT
