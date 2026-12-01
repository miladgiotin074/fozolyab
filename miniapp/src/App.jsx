import { useEffect, useMemo, useState } from "react";

const STEPS = {
  INTRO: "intro",
  FORM: "form",
  SCANNING: "scanning",
  RESULT: "result",
};

const FUN_LINES = [
  "داره پروفایلت رو زیر ذره‌بین می‌ذاره…",
  "احتمالاً داره استوری‌هات رو بدون لایک می‌بینه!",
  "فضولِ اصلی پیدا شد (البته شانسی 😄)",
  "این یکی بیشتر از بقیه کنجکاوه!",
];

function shuffleCopy(list) {
  const next = [...list];
  for (let i = next.length - 1; i > 0; i -= 1) {
    const j = Math.floor(Math.random() * (i + 1));
    [next[i], next[j]] = [next[j], next[i]];
  }
  return next;
}

function ConfettiBits() {
  const bits = useMemo(
    () =>
      Array.from({ length: 14 }, (_, index) => ({
        id: index,
        left: `${8 + index * 6.5}%`,
        delay: `${index * 0.05}s`,
        color: ["#ff8f6b", "#ffd56a", "#6fd6c2", "#c9b6ff"][index % 4],
      })),
    []
  );

  return (
    <div className="pointer-events-none absolute inset-x-0 top-8 h-32 overflow-hidden">
      {bits.map((bit) => (
        <span
          key={bit.id}
          className="absolute top-0 h-3 w-3 animate-confetti rounded-sm"
          style={{
            left: bit.left,
            animationDelay: bit.delay,
            backgroundColor: bit.color,
          }}
        />
      ))}
    </div>
  );
}

export default function App() {
  const [step, setStep] = useState(STEPS.INTRO);
  const [names, setNames] = useState(["", "", ""]);
  const [error, setError] = useState("");
  const [winner, setWinner] = useState("");
  const [funLine, setFunLine] = useState("");
  const [scanLabel, setScanLabel] = useState("در حال اسکن مخاطبین…");

  useEffect(() => {
    const tg = window.Telegram?.WebApp;
    if (!tg) return;

    tg.ready();
    tg.expand();
    tg.setHeaderColor("#f7f1ea");
    tg.setBackgroundColor("#f7f1ea");
  }, []);

  useEffect(() => {
    if (step !== STEPS.SCANNING) return undefined;

    const labels = [
      "در حال اسکن مخاطبین…",
      "داره چک می‌کنه کی بیشتر میاد…",
      "تحلیل رفتار فضولی…",
      "تقریباً آماده‌ست!",
    ];
    let index = 0;
    const interval = setInterval(() => {
      index = (index + 1) % labels.length;
      setScanLabel(labels[index]);
    }, 700);

    const timeout = setTimeout(() => {
      const cleaned = names.map((name) => name.trim()).filter(Boolean);
      const picked = cleaned[Math.floor(Math.random() * cleaned.length)];
      setWinner(picked);
      setFunLine(FUN_LINES[Math.floor(Math.random() * FUN_LINES.length)]);
      setStep(STEPS.RESULT);

      const tg = window.Telegram?.WebApp;
      tg?.HapticFeedback?.notificationOccurred("success");
    }, 2800);

    return () => {
      clearInterval(interval);
      clearTimeout(timeout);
    };
  }, [step, names]);

  const updateName = (index, value) => {
    setNames((prev) => {
      const next = [...prev];
      next[index] = value;
      return next;
    });
    setError("");
  };

  const startScan = () => {
    const cleaned = names.map((name) => name.trim());
    if (cleaned.some((name) => !name)) {
      setError("هر سه اسم رو وارد کن تا بتونیم فضول رو پیدا کنیم!");
      return;
    }

    const unique = new Set(cleaned.map((name) => name.toLowerCase()));
    if (unique.size < 3) {
      setError("اسم‌ها باید متفاوت باشن.");
      return;
    }

    setNames(cleaned);
    setStep(STEPS.SCANNING);
    window.Telegram?.WebApp?.HapticFeedback?.impactOccurred("medium");
  };

  const resetGame = () => {
    setNames(["", "", ""]);
    setWinner("");
    setFunLine("");
    setError("");
    setStep(STEPS.FORM);
  };

  const shareResult = () => {
    const text = `👀 طبق فضول‌یاب، ${winner} بیشتر از بقیه پروفایلم رو چک می‌کنه!\n(البته این ربات فقط برای فانه 😄)`;
    const tg = window.Telegram?.WebApp;

    if (tg?.openTelegramLink) {
      tg.openTelegramLink(
        `https://t.me/share/url?url=${encodeURIComponent("")}&text=${encodeURIComponent(text)}`
      );
      return;
    }

    if (navigator.share) {
      navigator.share({ text }).catch(() => {});
      return;
    }

    navigator.clipboard?.writeText(text);
  };

  return (
    <div className="relative mx-auto flex min-h-screen max-w-md flex-col px-5 pb-10 pt-6">
      <div className="pointer-events-none absolute -left-10 top-24 h-40 w-40 rounded-full bg-butter/50 blur-3xl" />
      <div className="pointer-events-none absolute -right-8 bottom-24 h-48 w-48 rounded-full bg-lilac/40 blur-3xl" />

      <header className="relative z-10 mb-6 text-center">
        <div className="mx-auto mb-3 flex h-16 w-16 animate-floaty items-center justify-center rounded-[1.35rem] bg-ink text-3xl shadow-soft">
          👀
        </div>
        <h1 className="font-display text-3xl font-extrabold tracking-tight text-ink">
          فضول‌یاب
        </h1>
        <p className="mt-2 text-sm leading-7 text-ink/70">
          فقط برای سرگرمی — هیچ پروفایلی واقعاً چک نمی‌شه!
        </p>
      </header>

      <main className="relative z-10 flex-1">
        {step === STEPS.INTRO && (
          <section className="animate-popIn rounded-[1.75rem] bg-white/75 p-6 shadow-soft backdrop-blur">
            <p className="text-base leading-8 text-ink/85">
              سه تا از مخاطبینت رو به ما بده تا بگیم کدوم‌شون بیشتر پروفایلت رو چک
              می‌کنه.
            </p>
            <div className="mt-4 rounded-2xl bg-butter/40 px-4 py-3 text-sm leading-7 text-ink/80">
              ⚠️ نتیجه کاملاً <b>رندوم</b> و جنبه <b>فان</b> داره. این ربات به
              هیچ دیتای واقعی دسترسی نداره.
            </div>
            <button
              type="button"
              onClick={() => setStep(STEPS.FORM)}
              className="mt-6 w-full rounded-2xl bg-ink px-4 py-3.5 text-base font-bold text-white transition hover:scale-[1.01] active:scale-[0.99]"
            >
              بزن بریم پیدا کنیم
            </button>
          </section>
        )}

        {step === STEPS.FORM && (
          <section className="animate-popIn rounded-[1.75rem] bg-white/75 p-6 shadow-soft backdrop-blur">
            <h2 className="text-xl font-bold text-ink">اسم سه تا مخاطب</h2>
            <p className="mt-1 text-sm leading-7 text-ink/65">
              هر اسمی که دوست داری؛ لازم نیست یوزرنیم واقعی باشه.
            </p>

            <div className="mt-5 space-y-3">
              {names.map((name, index) => (
                <label key={index} className="block">
                  <span className="mb-1.5 block text-sm font-medium text-ink/70">
                    مخاطب {index + 1}
                  </span>
                  <input
                    value={name}
                    onChange={(event) => updateName(index, event.target.value)}
                    placeholder={`مثلاً ${["سارا", "رضا", "مینا"][index]}`}
                    maxLength={32}
                    className="w-full rounded-2xl border border-ink/10 bg-fog px-4 py-3 text-base outline-none transition focus:border-peach focus:ring-4 focus:ring-peach/20"
                  />
                </label>
              ))}
            </div>

            {error && (
              <p className="mt-3 rounded-xl bg-peach/15 px-3 py-2 text-sm text-peach">
                {error}
              </p>
            )}

            <button
              type="button"
              onClick={startScan}
              className="mt-6 w-full rounded-2xl bg-peach px-4 py-3.5 text-base font-bold text-white shadow-[0_10px_25px_rgba(255,143,107,0.35)] transition hover:scale-[1.01] active:scale-[0.99]"
            >
              پیدا کردن فضول 🔍
            </button>
          </section>
        )}

        {step === STEPS.SCANNING && (
          <section className="animate-popIn flex min-h-[320px] flex-col items-center justify-center rounded-[1.75rem] bg-white/75 p-6 text-center shadow-soft backdrop-blur">
            <div className="relative mb-6 flex h-24 w-24 items-center justify-center">
              <div className="absolute inset-0 animate-spinSlow rounded-full border-4 border-lilac/40 border-t-peach" />
              <div className="absolute inset-3 animate-pulseGlow rounded-full bg-butter/50" />
              <span className="relative text-3xl">🕵️</span>
            </div>
            <h2 className="text-xl font-bold text-ink">{scanLabel}</h2>
            <p className="mt-2 text-sm text-ink/60">
              یادت باشه نتیجه شانسیه و فقط برای فان ساخته شده!
            </p>
            <div className="mt-6 flex flex-wrap justify-center gap-2">
              {shuffleCopy(names).map((name) => (
                <span
                  key={name}
                  className="rounded-full bg-ink/5 px-3 py-1.5 text-sm text-ink/75"
                >
                  {name}
                </span>
              ))}
            </div>
          </section>
        )}

        {step === STEPS.RESULT && (
          <section className="relative animate-popIn overflow-hidden rounded-[1.75rem] bg-white/80 p-6 shadow-soft backdrop-blur">
            <ConfettiBits />
            <p className="text-center text-sm font-medium text-ink/60">
              نتیجه فضول‌یاب
            </p>
            <h2 className="mt-3 text-center text-3xl font-extrabold text-ink">
              {winner}
            </h2>
            <p className="mt-3 text-center text-base leading-8 text-ink/80">
              {funLine}
            </p>

            <div className="mt-5 rounded-2xl bg-mint/25 px-4 py-3 text-center text-sm leading-7 text-ink/75">
              این فقط یه بازی شانسیه 🎲
              <br />
              هیچ پروفایلی واقعاً چک نشده و هیچ دیتایی جمع نمی‌شه.
            </div>

            <div className="mt-6 grid gap-3">
              <button
                type="button"
                onClick={shareResult}
                className="w-full rounded-2xl bg-ink px-4 py-3.5 text-base font-bold text-white transition hover:scale-[1.01] active:scale-[0.99]"
              >
                اشتراک‌گذاری نتیجه
              </button>
              <button
                type="button"
                onClick={resetGame}
                className="w-full rounded-2xl border border-ink/10 bg-fog px-4 py-3.5 text-base font-bold text-ink transition hover:bg-white"
              >
                دوباره بازی کن
              </button>
            </div>
          </section>
        )}
      </main>

      <footer className="relative z-10 mt-8 text-center text-xs leading-6 text-ink/45">
        فضول‌یاب · سرگرمی محض · بدون دسترسی واقعی به پروفایل
      </footer>
    </div>
  );
}
