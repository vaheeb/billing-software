/**
 * Centralised env validation. Fails fast at boot if anything required is
 * missing or weak — better to crash on startup than to ship a weak secret.
 */
const isProd = process.env.NODE_ENV === 'production';

function requireEnv(name: string, opts: { minLength?: number } = {}): string {
  const v = process.env[name];
  if (!v || v.trim() === '') {
    throw new Error(`[config] Missing required env var: ${name}`);
  }
  if (opts.minLength && v.length < opts.minLength) {
    throw new Error(
      `[config] ${name} must be at least ${opts.minLength} chars (got ${v.length}).`,
    );
  }
  return v;
}

// JWT_SECRET: required everywhere, must be ≥32 chars in production.
const JWT_SECRET_RAW = process.env.JWT_SECRET ?? '';
if (isProd) {
  if (!JWT_SECRET_RAW) {
    throw new Error('[config] JWT_SECRET is required in production.');
  }
  if (JWT_SECRET_RAW.length < 32) {
    throw new Error(
      `[config] JWT_SECRET must be ≥32 chars in production (got ${JWT_SECRET_RAW.length}).`,
    );
  }
  // Refuse to boot with the well-known committed dev secret.
  if (JWT_SECRET_RAW.startsWith('dev-secret')) {
    throw new Error(
      '[config] JWT_SECRET appears to be the committed dev secret. ' +
        'Generate a fresh one (≥32 random chars) before booting in production.',
    );
  }
}

// CORS allowlist. Comma-separated list of allowed origins, or '*' to allow all.
// In production, '*' is forbidden (would weaken CSRF posture with credentials).
const CORS_ORIGINS_RAW = process.env.CORS_ORIGINS ?? '*';
if (isProd && CORS_ORIGINS_RAW.trim() === '*') {
  throw new Error(
    '[config] CORS_ORIGINS cannot be "*" in production. ' +
      'Set a comma-separated allowlist (e.g. "https://app.vybix.in,https://admin.vybix.in").',
  );
}

export const config = {
  isProd,
  jwtSecret:
    JWT_SECRET_RAW || 'dev-secret-only-for-local-do-not-use-in-prod-32+',
  jwtAccessExpires: process.env.JWT_ACCESS_EXPIRES ?? '15m',
  jwtRefreshExpires: process.env.JWT_REFRESH_EXPIRES ?? '30d',
  corsOrigins:
    CORS_ORIGINS_RAW.trim() === '*'
      ? true
      : CORS_ORIGINS_RAW.split(',').map((s) => s.trim()).filter(Boolean),
  port: Number(process.env.PORT ?? 4000),
  logLevel: process.env.LOG_LEVEL ?? 'info',
  databaseUrl: requireEnv('DATABASE_URL'),
  trustProxy: (process.env.TRUST_PROXY ?? 'false') === 'true',
};
