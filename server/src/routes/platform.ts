import type { FastifyInstance } from 'fastify';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { ulid } from 'ulid';
import fs from 'node:fs/promises';
import path from 'node:path';
import { ShopRoleType, SubscriptionStatus, ShopType } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePlatform } from '../lib/permissions.js';
import {
  OWNER_PERMISSIONS,
  BRANCH_MANAGER_PERMISSIONS,
} from '../lib/permissionCatalog.js';

const UPLOADS_ROOT = path.resolve(process.cwd(), 'uploads');
const LOGOS_DIR = path.join(UPLOADS_ROOT, 'shop-logos');

async function ensureLogosDir() {
  await fs.mkdir(LOGOS_DIR, { recursive: true });
}

export async function platformRoutes(app: FastifyInstance) {
  // â”€â”€ Stats (dashboard) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/platform/stats',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;

      const [total, trial, active, suspended, cancelled, recent] =
        await Promise.all([
          prisma.shop.count(),
          prisma.shop.count({ where: { subscriptionStatus: 'FREE_TRIAL' } }),
          prisma.shop.count({ where: { subscriptionStatus: 'ACTIVE' } }),
          prisma.shop.count({ where: { subscriptionStatus: 'SUSPENDED' } }),
          prisma.shop.count({ where: { subscriptionStatus: 'CANCELLED' } }),
          prisma.shop.findMany({
            orderBy: { createdAt: 'desc' },
            take: 6,
            select: {
              id: true,
              name: true,
              logoUrl: true,
              shopType: true,
              ownerName: true,
              ownerPhone: true,
              city: true,
              subscriptionStatus: true,
              createdAt: true,
            },
          }),
        ]);

      return reply.send({
        counts: { total, trial, active, suspended, cancelled },
        recentShops: recent,
      });
    },
  );

  // â”€â”€ List shops â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/platform/shops',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;

      const q = (req.query as { q?: string; status?: string }) ?? {};
      const where: any = {};
      if (q.q) {
        where.OR = [
          { name: { contains: q.q, mode: 'insensitive' } },
          { ownerName: { contains: q.q, mode: 'insensitive' } },
          { ownerPhone: { contains: q.q } },
        ];
      }
      if (q.status && q.status !== 'ALL') {
        where.subscriptionStatus = q.status;
      }

      const shops = await prisma.shop.findMany({
        where,
        orderBy: { createdAt: 'desc' },
        include: {
          _count: { select: { branches: true, users: true } },
          onboardedBy: { select: { name: true } },
        },
      });
      return reply.send({ shops });
    },
  );

  // â”€â”€ Onboard new shop (Shop + Branch + default roles + Owner user) â”€
  const onboardBody = z.object({
    shopName: z.string().min(2),
    shopType: z.enum(['MOBILE', 'COMPUTER', 'BOTH']).default('BOTH'),
    gstin: z.string().optional().nullable(),
    city: z.string().optional(),
    pincode: z.string().optional(),
    addressLine: z.string().optional(),
    branchName: z.string().min(2).default('Main Branch'),
    branchCode: z.string().min(2).max(12),
    ownerName: z.string().min(2),
    ownerPhone: z.string().min(6),
    ownerEmail: z.string().email().optional().nullable(),
    ownerPassword: z.string().min(8).max(128),
  });

  app.post(
    '/platform/shops',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;

      const parsed = onboardBody.safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const d = parsed.data;
      const p = req.user as { kind: 'platform'; sub: string };

      // Check phone not already used by a shop user
      const existing = await prisma.user.findFirst({
        where: { phone: d.ownerPhone },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'PHONE_TAKEN',
          message:
            'This phone number is already in use by another shop user. Pick a different number.',
        });
      }

      const shopId = ulid();
      const branchId = ulid();
      const ownerRoleId = ulid();
      const branchManagerRoleId = ulid();
      const staffRoleId = ulid();
      const userId = ulid();
      const ownerPasswordHash = await bcrypt.hash(d.ownerPassword, 10);

      // Resolve trial length from PlatformSettings (default 14 days).
      const platformCfg = await prisma.platformSettings.upsert({
        where: { id: 'singleton' },
        update: {},
        create: { id: 'singleton' },
      });
      const trialDays = Math.max(1, platformCfg.trialDays);
      const trialStartedAt = new Date();
      const trialUntil = new Date(
        trialStartedAt.getTime() + trialDays * 24 * 60 * 60 * 1000,
      );

      try {
        await prisma.$transaction([
          prisma.shop.create({
            data: {
              id: shopId,
              name: d.shopName,
              shopType: d.shopType as ShopType,
              gstin: d.gstin ?? null,
              ownerName: d.ownerName,
              ownerPhone: d.ownerPhone,
              ownerEmail: d.ownerEmail ?? null,
              addressLine: d.addressLine ?? null,
              city: d.city ?? null,
              pincode: d.pincode ?? null,
              state: 'Kerala',
              subscriptionStatus: SubscriptionStatus.FREE_TRIAL,
              subscriptionUntil: trialUntil,
              onboardedById: p.sub,
            },
          }),
          prisma.branch.create({
            data: {
              id: branchId,
              shopId,
              name: d.branchName,
              code: d.branchCode,
              isMain: true,
            },
          }),
          prisma.role.create({
            data: {
              id: ownerRoleId,
              shopId,
              name: 'Owner',
              type: ShopRoleType.OWNER,
              permissions: OWNER_PERMISSIONS,
            },
          }),
          prisma.role.create({
            data: {
              id: branchManagerRoleId,
              shopId,
              name: 'Branch Manager',
              type: ShopRoleType.MANAGER,
              // Day-to-day operational control + can hire/pay/disable staff,
              // but cannot manage branches, roles, or shop-wide settings.
              permissions: BRANCH_MANAGER_PERMISSIONS,
            },
          }),
          prisma.role.create({
            data: {
              id: staffRoleId,
              shopId,
              name: 'Staff',
              type: ShopRoleType.STAFF,
              // Empty by default — Owner picks perms in Roles & Permissions.
              permissions: [],
            },
          }),
          prisma.user.create({
            data: {
              id: userId,
              shopId,
              primaryBranchId: branchId,
              roleId: ownerRoleId,
              name: d.ownerName,
              phone: d.ownerPhone,
              email: d.ownerEmail ?? null,
              passwordHash: ownerPasswordHash,
            },
          }),
        ]);
      } catch (e: any) {
        req.log.error({ err: e }, 'onboard failed');
        return reply
          .code(500)
          .send({ error: 'ONBOARD_FAILED', message: 'Could not onboard shop.' });
      }

      const shop = await prisma.shop.findUnique({
        where: { id: shopId },
        include: { _count: { select: { branches: true, users: true } } },
      });
      return reply.code(201).send({
        shop,
        ownerLogin: {
          phone: d.ownerPhone,
          note:
            'Share these credentials with the shop owner. They can change the password from Settings.',
        },
      });
    },
  );

  // â”€â”€ Upload / replace shop logo (multipart) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.post(
    '/platform/shops/:id/logo',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;

      const { id } = req.params as { id: string };
      const shop = await prisma.shop.findUnique({ where: { id } });
      if (!shop) return reply.code(404).send({ error: 'NOT_FOUND' });

      const file = await req.file();
      if (!file) {
        return reply
          .code(400)
          .send({ error: 'NO_FILE', message: 'Upload a file as "logo".' });
      }

      const mime = file.mimetype;
      const allowed: Record<string, string> = {
        'image/png': 'png',
        'image/jpeg': 'jpg',
        'image/webp': 'webp',
      };
      const ext = allowed[mime];
      if (!ext) {
        return reply.code(400).send({
          error: 'BAD_MIME',
          message: 'Only PNG, JPEG, or WEBP allowed.',
        });
      }

      await ensureLogosDir();
      const filename = `${id}.${ext}`;
      const fullPath = path.join(LOGOS_DIR, filename);

      // Remove old files of other extensions (if switching format)
      for (const otherExt of Object.values(allowed)) {
        if (otherExt === ext) continue;
        await fs
          .rm(path.join(LOGOS_DIR, `${id}.${otherExt}`), { force: true })
          .catch(() => {});
      }

      const buf = await file.toBuffer();
      if (buf.byteLength > 2 * 1024 * 1024) {
        return reply
          .code(413)
          .send({ error: 'TOO_LARGE', message: 'Max file size 2 MB.' });
      }
      await fs.writeFile(fullPath, buf);

      const logoUrl = `/uploads/shop-logos/${filename}`;
      const updated = await prisma.shop.update({
        where: { id },
        data: { logoUrl },
      });
      return reply.send({ shop: updated });
    },
  );

  // â”€â”€ List platform admins (super-admin only) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/platform/admins',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;

      const admins = await prisma.platformUser.findMany({
        orderBy: [{ role: 'asc' }, { createdAt: 'asc' }],
        select: {
          id: true,
          name: true,
          email: true,
          phone: true,
          role: true,
          active: true,
          createdAt: true,
          createdById: true,
          createdBy: { select: { id: true, name: true } },
        },
      });
      return reply.send({ admins });
    },
  );

  // â”€â”€ Create a platform admin â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const createAdminBody = z.object({
    name: z.string().min(2),
    email: z.string().email(),
    phone: z.string().min(6),
    password: z.string().min(8).max(128),
  });

  app.post(
    '/platform/admins',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;

      const parsed = createAdminBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;

      // Check uniqueness
      const existing = await prisma.platformUser.findFirst({
        where: {
          OR: [{ email: d.email }, { phone: d.phone }],
        },
      });
      if (existing) {
        return reply.code(409).send({
          error: 'TAKEN',
          message:
            existing.email === d.email
              ? 'That email is already in use.'
              : 'That phone is already in use.',
        });
      }

      const me = req.user as { kind: 'platform'; sub: string };
      const created = await prisma.platformUser.create({
        data: {
          id: ulid(),
          name: d.name,
          email: d.email,
          phone: d.phone,
          passwordHash: await bcrypt.hash(d.password, 10),
          role: 'PLATFORM_ADMIN',
          createdById: me.sub,
        },
        select: {
          id: true,
          name: true,
          email: true,
          phone: true,
          role: true,
          active: true,
          createdAt: true,
        },
      });
      return reply.code(201).send({ admin: created });
    },
  );

  // â”€â”€ Update: activate/deactivate or reset password â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const patchAdminBody = z.object({
    active: z.boolean().optional(),
    password: z.string().min(8).max(128).optional(),
    name: z.string().min(2).optional(),
  });

  app.patch(
    '/platform/admins/:id',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;

      const { id } = req.params as { id: string };
      const parsed = patchAdminBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });

      const target = await prisma.platformUser.findUnique({ where: { id } });
      if (!target) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (target.role === 'SUPER_ADMIN') {
        return reply.code(400).send({
          error: 'CANNOT_MODIFY_SUPER_ADMIN',
          message: 'Super admins cannot be modified from here.',
        });
      }

      const updated = await prisma.platformUser.update({
        where: { id },
        data: {
          ...(parsed.data.active !== undefined
            ? { active: parsed.data.active }
            : {}),
          ...(parsed.data.name ? { name: parsed.data.name } : {}),
          ...(parsed.data.password
            ? { passwordHash: await bcrypt.hash(parsed.data.password, 10) }
            : {}),
        },
        select: {
          id: true,
          name: true,
          email: true,
          phone: true,
          role: true,
          active: true,
          createdAt: true,
        },
      });
      return reply.send({ admin: updated });
    },
  );

  // â”€â”€ Platform settings (read) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/platform/settings',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const s = await prisma.platformSettings.upsert({
        where: { id: 'singleton' },
        update: {},
        create: { id: 'singleton' },
      });
      return reply.send({ settings: s });
    },
  );

  // â”€â”€ Platform settings (update â€” super admin only) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const settingsBody = z.object({
    platformName: z.string().min(1).optional(),
    supportEmail: z.string().email().optional().nullable(),
    supportPhone: z.string().optional().nullable(),
    supportWebsite: z.string().optional().nullable(),
    trialDays: z.number().int().min(0).max(365).optional(),
    termsUrl: z.string().optional().nullable(),
    privacyUrl: z.string().optional().nullable(),
  });

  app.put(
    '/platform/settings',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply, ['SUPER_ADMIN']);
      if (!plat) return;
      const parsed = settingsBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const me = req.user as { kind: 'platform'; sub: string };
      const s = await prisma.platformSettings.upsert({
        where: { id: 'singleton' },
        update: { ...parsed.data, updatedById: me.sub },
        create: {
          id: 'singleton',
          ...parsed.data,
          updatedById: me.sub,
        },
      });
      return reply.send({ settings: s });
    },
  );

  // â”€â”€ Update own profile (platform user) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const profileBody = z.object({
    name: z.string().min(2).optional(),
    email: z.string().email().optional(),
    phone: z.string().min(6).optional(),
  });
  app.patch(
    '/platform/me',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const parsed = profileBody.safeParse(req.body);
      if (!parsed.success) {
        return reply
          .code(400)
          .send({ error: 'INVALID_INPUT', details: parsed.error.flatten() });
      }
      const me = req.user as { kind: 'platform'; sub: string };

      if (parsed.data.email) {
        const clash = await prisma.platformUser.findFirst({
          where: { email: parsed.data.email, id: { not: me.sub } },
        });
        if (clash)
          return reply.code(409).send({
            error: 'EMAIL_TAKEN',
            message: 'That email is already in use.',
          });
      }
      if (parsed.data.phone) {
        const clash = await prisma.platformUser.findFirst({
          where: { phone: parsed.data.phone, id: { not: me.sub } },
        });
        if (clash)
          return reply.code(409).send({
            error: 'PHONE_TAKEN',
            message: 'That phone is already in use.',
          });
      }
      const updated = await prisma.platformUser.update({
        where: { id: me.sub },
        data: parsed.data,
        select: {
          id: true,
          name: true,
          email: true,
          phone: true,
          role: true,
          active: true,
        },
      });
      return reply.send({ user: updated });
    },
  );

  // â”€â”€ Change own password (platform user) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const passwordBody = z.object({
    currentPassword: z.string().min(1),
    newPassword: z.string().min(8).max(128),
  });
  app.post(
    '/platform/me/password',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;
      const parsed = passwordBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const me = req.user as { kind: 'platform'; sub: string };
      const user = await prisma.platformUser.findUnique({
        where: { id: me.sub },
      });
      if (!user) return reply.code(404).send({ error: 'NOT_FOUND' });
      const ok = await bcrypt.compare(
        parsed.data.currentPassword,
        user.passwordHash,
      );
      if (!ok) {
        return reply.code(400).send({
          error: 'WRONG_PASSWORD',
          message: 'Current password is incorrect.',
        });
      }
      await prisma.platformUser.update({
        where: { id: me.sub },
        data: { passwordHash: await bcrypt.hash(parsed.data.newPassword, 10) },
      });
      return reply.send({ ok: true });
    },
  );

  // â”€â”€ Change shop status â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const statusBody = z.object({
    status: z.enum(['FREE_TRIAL', 'ACTIVE', 'SUSPENDED', 'CANCELLED']),
    subscriptionUntil: z.string().datetime().optional().nullable(),
  });

  app.patch(
    '/platform/shops/:id/status',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const plat = await requirePlatform(req, reply);
      if (!plat) return;

      const { id } = req.params as { id: string };
      const parsed = statusBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      }
      const shop = await prisma.shop.update({
        where: { id },
        data: {
          subscriptionStatus: parsed.data.status,
          subscriptionUntil: parsed.data.subscriptionUntil
            ? new Date(parsed.data.subscriptionUntil)
            : null,
        },
      });
      return reply.send({ shop });
    },
  );
}
