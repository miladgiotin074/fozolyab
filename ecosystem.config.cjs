module.exports = {
  apps: [
    {
      name: "fozolyab-bot",
      cwd: "./bot",
      script: "index.js",
      instances: 1,
      autorestart: true,
      watch: false,
      max_memory_restart: "200M",
      env: {
        NODE_ENV: "production",
      },
    },
  ],
};
