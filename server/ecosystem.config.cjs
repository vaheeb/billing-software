/**
 * PM2 process file for Vybix API.
 *
 * Usage from `server/`:
 *
 *   npx pm2 start ecosystem.config.cjs        # start (or restart)
 *   npx pm2 logs vybix-api                    # tail logs
 *   npx pm2 stop vybix-api                    # stop
 *   npx pm2 restart vybix-api                 # restart
 *   npx pm2 save                              # persist startup list
 *   npx pm2 startup                           # auto-start on boot
 *
 * The `watch` flag is OFF intentionally — pm2 + tsx-watch interact
 * badly. For active dev where you want hot reload, run `npm run dev`
 * directly. PM2 is for "I want the API up reliably while I work on
 * the mobile app".
 */
module.exports = {
  apps: [
    {
      name: 'vybix-api',
      script: 'node_modules/tsx/dist/cli.mjs',
      args: '--env-file=.env src/index.ts',
      cwd: __dirname,
      autorestart: true,
      watch: false,
      max_restarts: 10,
      min_uptime: '10s',
      restart_delay: 2000,
      kill_timeout: 5000,
      env: {
        NODE_ENV: 'development',
      },
      log_date_format: 'YYYY-MM-DD HH:mm:ss',
      out_file: 'logs/api.out.log',
      error_file: 'logs/api.err.log',
      merge_logs: true,
    },
  ],
};
