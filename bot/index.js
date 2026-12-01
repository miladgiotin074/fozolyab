import "dotenv/config";
import { Telegraf, Markup } from "telegraf";

const token = process.env.BOT_TOKEN;
const webAppUrl = process.env.WEBAPP_URL;

if (!token) {
  console.error("BOT_TOKEN در فایل .env تنظیم نشده است.");
  process.exit(1);
}

if (!webAppUrl) {
  console.error("WEBAPP_URL در فایل .env تنظیم نشده است.");
  process.exit(1);
}

const bot = new Telegraf(token);

const welcomeText = `
👀 <b>سلام! به فضول‌یاب خوش اومدی</b>

اینجا می‌فهمی کدوم یکی از دوستات بیشتر پروفایلت رو چک می‌کنه…
البته <b>کاملاً شانسی و فقط برای فان</b> 😄

هیچ دسترسی واقعی به پروفایل کسی نداریم.
فقط سه تا اسم بده، بقیه رو بسپار به شانس!

روی دکمه پایین بزن و شروع کن 👇
`.trim();

bot.start(async (ctx) => {
  await ctx.reply(welcomeText, {
    parse_mode: "HTML",
    ...Markup.inlineKeyboard([
      Markup.button.webApp("🔍 باز کردن فضول‌یاب", webAppUrl),
    ]),
  });
});

bot.command("help", async (ctx) => {
  await ctx.reply(
    `
❓ <b>راهنما</b>

۱. مینی‌اپ رو باز کن
۲. اسم سه تا از مخاطبینت رو وارد کن
۳. ببین «فضول» کیه (رندوم و فان!)

⚠️ این ربات صرفاً جنبه سرگرمی داره و هیچ اطلاعات واقعی از کسی نمی‌خونه.
`.trim(),
    {
      parse_mode: "HTML",
      ...Markup.inlineKeyboard([
        Markup.button.webApp("🔍 شروع بازی", webAppUrl),
      ]),
    }
  );
});

bot.command("play", async (ctx) => {
  await ctx.reply("بریم ببینیم فضول کیه 👀", {
    ...Markup.inlineKeyboard([
      Markup.button.webApp("🔍 باز کردن فضول‌یاب", webAppUrl),
    ]),
  });
});

bot.on("message", async (ctx) => {
  await ctx.reply(
    "برای بازی، از دکمه مینی‌اپ استفاده کن 👇\nاین ربات فقط برای سرگرمیه!",
    Markup.inlineKeyboard([
      Markup.button.webApp("🔍 باز کردن فضول‌یاب", webAppUrl),
    ])
  );
});

bot.launch().then(() => {
  console.log("ربات فضول‌یاب آماده است ✅");
});

process.once("SIGINT", () => bot.stop("SIGINT"));
process.once("SIGTERM", () => bot.stop("SIGTERM"));
