/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{js,jsx}"],
  theme: {
    extend: {
      fontFamily: {
        display: ['"Vazirmatn"', "Tahoma", "sans-serif"],
        body: ['"Vazirmatn"', "Tahoma", "sans-serif"],
      },
      colors: {
        ink: "#1a1523",
        peach: "#ff8f6b",
        butter: "#ffd56a",
        mint: "#6fd6c2",
        lilac: "#c9b6ff",
        fog: "#f7f1ea",
      },
      boxShadow: {
        soft: "0 18px 50px rgba(26, 21, 35, 0.18)",
      },
      keyframes: {
        floaty: {
          "0%, 100%": { transform: "translateY(0px)" },
          "50%": { transform: "translateY(-8px)" },
        },
        pulseGlow: {
          "0%, 100%": { boxShadow: "0 0 0 0 rgba(255, 143, 107, 0.45)" },
          "50%": { boxShadow: "0 0 0 14px rgba(255, 143, 107, 0)" },
        },
        spinSlow: {
          from: { transform: "rotate(0deg)" },
          to: { transform: "rotate(360deg)" },
        },
        popIn: {
          "0%": { opacity: "0", transform: "scale(0.85) translateY(12px)" },
          "100%": { opacity: "1", transform: "scale(1) translateY(0)" },
        },
        confetti: {
          "0%": { transform: "translateY(0) rotate(0deg)", opacity: "1" },
          "100%": { transform: "translateY(120px) rotate(180deg)", opacity: "0" },
        },
      },
      animation: {
        floaty: "floaty 3s ease-in-out infinite",
        pulseGlow: "pulseGlow 1.8s ease-out infinite",
        spinSlow: "spinSlow 1.2s linear infinite",
        popIn: "popIn 0.45s ease-out both",
        confetti: "confetti 1.2s ease-out forwards",
      },
    },
  },
  plugins: [],
};
