import './types.js'; // module augmentation for FastifyJWT
import path from 'node:path';
import fs from 'node:fs/promises';
import Fastify from 'fastify';
import fastifyCors from '@fastify/cors';
import fastifyJwt from '@fastify/jwt';
import fastifyMultipart from '@fastify/multipart';
import fastifyStatic from '@fastify/static';
import fastifyHelmet from '@fastify/helmet';
import fastifyRateLimit from '@fastify/rate-limit';
import { config } from './lib/config.js';
import { authRoutes } from './routes/auth.js';
import { meRoutes } from './routes/me.js';
import { platformRoutes } from './routes/platform.js';
import { attendanceRoutes } from './routes/attendance.js';
import { staffRoutes } from './routes/staff.js';
import { leaveRoutes } from './routes/leaves.js';
import { serviceRoutes } from './routes/services.js';
import { stockAuditRoutes } from './routes/stockAudits.js';
import { partnerRoutes } from './routes/partners.js';
import { supplierRoutes } from './routes/suppliers.js';
import { shopSettingsRoutes } from './routes/shopSettings.js';
import { productRoutes } from './routes/products.js';
import { customerRoutes } from './routes/customers.js';
import { invoiceRoutes } from './routes/invoices.js';
import { expenseRoutes } from './routes/expenses.js';
import { incomeRoutes } from './routes/incomes.js';
import { reportRoutes } from './routes/reports.js';
import { roleRoutes } from './routes/roles.js';
import { branchRoutes } from './routes/branches.js';
import { exchangeRoutes } from './routes/exchanges.js';
import { salesReturnRoutes } from './routes/salesReturns.js';
import { usedPhoneIntakeRoutes } from './routes/usedPhoneIntakes.js';
import { activityRoutes } from './routes/activity.js';
import { whatsappRoutes } from './routes/whatsapp.js';
import { startWhatsAppCron } from './lib/whatsapp/cron.js';
import { startRenewalCron } from './lib/billing/renewalCron.js';
import { billingRoutes } from './routes/billing.js';

async function build() {
  const app = Fastify({
    logger: {
      transport:
        process.env.NODE_ENV === 'development'
          ? {
              target: 'pino-pretty',
              options: { colorize: true, translateTime: 'HH:MM:ss' },
            }
          : undefined,
      level: config.logLevel,
    },
    // Honour X-Forwarded-* only when explicitly running behind a trusted proxy.
    // Default false avoids spoofed `request.ip` / `request.protocol`.
    trustProxy: config.trustProxy,
    // Reject excessive body sizes early (1 MB JSON).
    bodyLimit: 1024 * 1024,
  });

  // ── Security headers (helmet) ────────────────────────────────
  await app.register(fastifyHelmet, {
    // Disable CSP for the API surface — there's no HTML to protect.
    contentSecurityPolicy: false,
    // Don't sniff content types.
    noSniff: true,
    // Frame-deny.
    frameguard: { action: 'deny' },
    // Refuse to be loaded as a plugin in older browsers.
    xPoweredBy: false,
  });

  // ── CORS ─────────────────────────────────────────────────────
  // In production, config.corsOrigins is a strict allowlist.
  // In dev, config.corsOrigins is `true` (reflect any origin).
  await app.register(fastifyCors, {
    origin: config.corsOrigins,
    credentials: true,
  });

  // ── Rate limit (global default; auth routes get a stricter override) ─
  await app.register(fastifyRateLimit, {
    global: true,
    max: 300, // 300 req/min per IP per route by default
    timeWindow: '1 minute',
    allowList: (req) => req.url === '/health',
    keyGenerator: (req) => {
      // If authenticated, key by user id so multiple users behind a NAT
      // each get their own bucket. Otherwise fall back to IP.
      const u: any = (req as any).user;
      return u?.sub ? `u:${u.sub}` : `ip:${req.ip}`;
    },
  });

  // ── JWT ──────────────────────────────────────────────────────
  await app.register(fastifyJwt, {
    secret: config.jwtSecret,
  });

  // ── Razorpay webhook raw-body capture ────────────────────────
  // Razorpay signs the EXACT raw bytes of the webhook POST. Fastify's
  // default JSON parser re-stringifies the body, which breaks HMAC
  // verification. We register a one-off content-type parser that
  // attaches the raw string to the request before parsing JSON.
  app.addContentTypeParser(
    'application/json',
    { parseAs: 'string' },
    (req, body, done) => {
      try {
        const json = body && typeof body === 'string' && body.length
          ? JSON.parse(body as string)
          : {};
        // Stash the raw bytes for signature verification.
        (req as unknown as { rawBody?: string }).rawBody = body as string;
        done(null, json);
      } catch (e) {
        done(e as Error, undefined);
      }
    },
  );

  // ── Multipart (logo uploads) ─────────────────────────────────
  await app.register(fastifyMultipart, {
    limits: {
      fileSize: 2 * 1024 * 1024, // 2 MB
      files: 1,
      fields: 10,
    },
    attachFieldsToBody: false,
  });

  // ── Static uploads (shop logos, etc.) ────────────────────────
  const uploadsRoot = path.resolve(process.cwd(), 'uploads');
  await fs.mkdir(uploadsRoot, { recursive: true });
  await app.register(fastifyStatic, {
    root: uploadsRoot,
    prefix: '/uploads/',
    decorateReply: false,
    // Don't list directory contents.
    index: false,
    // Set sane cache headers — logos are immutable per shop until reuploaded.
    setHeaders: (res) => {
      res.setHeader('Cache-Control', 'public, max-age=86400');
      res.setHeader('X-Content-Type-Options', 'nosniff');
    },
  });

  // ── Auth decorator ───────────────────────────────────────────
  app.decorate('authenticate', async (req: any, reply: any) => {
    try {
      await req.jwtVerify();
    } catch {
      reply.code(401).send({ error: 'UNAUTHORIZED' });
    }
  });

  // ── Global error handler (no stack/Prisma leakage in prod) ───
  app.setErrorHandler((err, req, reply) => {
    // Already-sent reply: nothing to do.
    if (reply.sent) return;
    // Validation/rate-limit errors keep their own code/payload.
    const status = err.statusCode && err.statusCode >= 400 ? err.statusCode : 500;
    req.log.error({ err, url: req.url, method: req.method }, 'request failed');
    if (status >= 500) {
      reply.code(500).send({
        error: 'INTERNAL_ERROR',
        message: config.isProd
          ? 'Something went wrong. Please try again.'
          : err.message,
      });
      return;
    }
    reply.code(status).send({
      error: (err as any).code || 'ERROR',
      message: err.message,
    });
  });

  // ── Routes ───────────────────────────────────────────────────
  app.get('/health', async () => ({
    ok: true,
    service: 'vybix-api',
    time: new Date().toISOString(),
  }));

  await app.register(authRoutes);

  await app.register(meRoutes);
  await app.register(platformRoutes);
  await app.register(attendanceRoutes);
  await app.register(staffRoutes);
  await app.register(leaveRoutes);
  await app.register(serviceRoutes);
  await app.register(stockAuditRoutes);
  await app.register(partnerRoutes);
  await app.register(supplierRoutes);
  await app.register(shopSettingsRoutes);
  await app.register(productRoutes);
  await app.register(customerRoutes);
  await app.register(invoiceRoutes);
  await app.register(expenseRoutes);
  await app.register(incomeRoutes);
  await app.register(reportRoutes);
  await app.register(roleRoutes);
  await app.register(branchRoutes);
  await app.register(exchangeRoutes);
  await app.register(salesReturnRoutes);
  await app.register(usedPhoneIntakeRoutes);
  await app.register(activityRoutes);
  await app.register(whatsappRoutes);
  await app.register(billingRoutes);

  return app;
}

build()
  .then((app) =>
    app.listen({ port: config.port, host: '0.0.0.0' }).then(() => {
      app.log.info(`🚀 Vybix API listening on :${config.port}`);
      // Boot the WhatsApp scheduler — daily digest + payment
      // reminders. Safe to call once per process.
      startWhatsAppCron();
      // Daily subscription lifecycle sweep (04:00 IST = 22:30 UTC).
      // Trial expiry, paid-renewal reminders, lapsed-plan suspension.
      startRenewalCron();
    }),
  )
  .catch((err) => {
    console.error(err);
    process.exit(1);
  });
