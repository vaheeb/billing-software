import type { FastifyInstance } from 'fastify';
import bcrypt from 'bcryptjs';
import fs from 'node:fs/promises';
import path from 'node:path';
import { z } from 'zod';
import { ShopType } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission, requireShopUser } from '../lib/permissions.js';

const UPLOADS_ROOT = path.resolve(process.cwd(), 'uploads');
const LOGOS_DIR = path.join(UPLOADS_ROOT, 'shop-logos');

export async function shopSettingsRoutes(app: FastifyInstance) {
  // â”€â”€ Update own profile (shop user) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const profileBody = z.object({
    name: z.string().min(2).optional(),
    email: z.string().email().nullable().optional(),
    phone: z.string().min(6).optional(),
  });

  app.patch(
    '/shop/me',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const parsed = profileBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      // Check phone uniqueness within shop
      if (parsed.data.phone) {
        const clash = await prisma.user.findFirst({
          where: {
            shopId: user.shopId,
            phone: parsed.data.phone,
            id: { not: user.sub },
          },
        });
        if (clash) {
          return reply.code(409).send({
            error: 'PHONE_TAKEN',
            message: 'That phone is already in use by someone in your shop.',
          });
        }
      }
      const updated = await prisma.user.update({
        where: { id: user.sub },
        data: {
          ...(parsed.data.name ? { name: parsed.data.name } : {}),
          ...(parsed.data.email !== undefined
            ? { email: parsed.data.email }
            : {}),
          ...(parsed.data.phone ? { phone: parsed.data.phone } : {}),
        },
        select: {
          id: true,
          name: true,
          email: true,
          phone: true,
        },
      });
      return reply.send({ user: updated });
    },
  );

  // â”€â”€ Change own password (shop user) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const passwordBody = z.object({
    currentPassword: z.string().min(1),
    newPassword: z.string().min(8).max(128),
  });
  app.post(
    '/shop/me/password',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const parsed = passwordBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });
      const u = await prisma.user.findUnique({ where: { id: user.sub } });
      if (!u) return reply.code(404).send({ error: 'NOT_FOUND' });
      const ok = await bcrypt.compare(
        parsed.data.currentPassword,
        u.passwordHash,
      );
      if (!ok) {
        return reply.code(400).send({
          error: 'WRONG_PASSWORD',
          message: 'Current password is incorrect.',
        });
      }
      await prisma.user.update({
        where: { id: user.sub },
        data: { passwordHash: await bcrypt.hash(parsed.data.newPassword, 10) },
      });
      return reply.send({ ok: true });
    },
  );

  // â”€â”€ Get my shop's info (any shop user) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  app.get(
    '/my-shop',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const shop = await prisma.shop.findUnique({
        where: { id: user.shopId },
        include: {
          _count: {
            select: { branches: true, users: true, invoices: true },
          },
        },
      });
      if (!shop) return reply.code(404).send({ error: 'NOT_FOUND' });

      // Also include public platform info (support email etc.) for shop users.
      const platform = await prisma.platformSettings.upsert({
        where: { id: 'singleton' },
        update: {},
        create: { id: 'singleton' },
      });
      return reply.send({
        shop,
        platform: {
          platformName: platform.platformName,
          supportEmail: platform.supportEmail,
          supportPhone: platform.supportPhone,
          supportWebsite: platform.supportWebsite,
          termsUrl: platform.termsUrl,
          privacyUrl: platform.privacyUrl,
          trialDays: platform.trialDays,
        },
        // Authoritative server time — the desktop client caches this
        // and detects clock-tampering when the local clock skews
        // backwards from the last value seen.
        serverNow: new Date().toISOString(),
      });
    },
  );

  // â”€â”€ Update my shop info (owner / settings.manage) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  const shopBody = z.object({
    name: z.string().min(2).optional(),
    shopType: z.enum(['MOBILE', 'COMPUTER', 'BOTH']).optional(),
    gstin: z.string().nullable().optional(),
    ownerName: z.string().optional(),
    ownerPhone: z.string().optional(),
    ownerEmail: z.string().email().nullable().optional(),
    addressLine: z.string().nullable().optional(),
    city: z.string().nullable().optional(),
    state: z.string().optional(),
    pincode: z.string().nullable().optional(),
    // Print preferences (Settings → Print Setup)
    printSize: z.enum(['THERMAL_58', 'THERMAL_80', 'A5', 'A4']).optional(),
    printTemplate: z
      .enum([
        'CLASSIC',
        'MODERN_COMPACT',
        'MINIMAL_MONO',
        'PREMIUM_BRANDED',
        'DETAILED_GST',
      ])
      .optional(),
    receiptFooter: z.string().max(240).nullable().optional(),
    // Master GST switch — when false every new bill is created with
    // taxRatePct=0 across the board. Owners flip this in
    // Settings → GST when their shop isn't GST-registered.
    gstEnabled: z.boolean().optional(),
    // Saved Windows printer names (Settings → Receipts & Print →
    // Printers).  Sent verbatim from the desktop client.
    defaultPrinterName: z.string().max(160).nullable().optional(),
    thermalPrinterName: z.string().max(160).nullable().optional(),
  });
  app.patch(
    '/my-shop',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;
      const parsed = shopBody.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: 'INVALID_INPUT',
          details: parsed.error.flatten(),
        });
      }
      const d = parsed.data;
      const updated = await prisma.shop.update({
        where: { id: user.shopId },
        data: {
          ...(d.name !== undefined ? { name: d.name } : {}),
          ...(d.shopType !== undefined
            ? { shopType: d.shopType as ShopType }
            : {}),
          ...(d.gstin !== undefined ? { gstin: d.gstin } : {}),
          ...(d.ownerName !== undefined ? { ownerName: d.ownerName } : {}),
          ...(d.ownerPhone !== undefined ? { ownerPhone: d.ownerPhone } : {}),
          ...(d.ownerEmail !== undefined ? { ownerEmail: d.ownerEmail } : {}),
          ...(d.addressLine !== undefined
            ? { addressLine: d.addressLine }
            : {}),
          ...(d.city !== undefined ? { city: d.city } : {}),
          ...(d.state !== undefined ? { state: d.state } : {}),
          ...(d.pincode !== undefined ? { pincode: d.pincode } : {}),
          ...(d.printSize !== undefined
            ? { printSize: d.printSize as any }
            : {}),
          ...(d.printTemplate !== undefined
            ? { printTemplate: d.printTemplate as any }
            : {}),
          ...(d.receiptFooter !== undefined
            ? { receiptFooter: d.receiptFooter }
            : {}),
          ...(d.gstEnabled !== undefined
            ? { gstEnabled: d.gstEnabled }
            : {}),
          ...(d.defaultPrinterName !== undefined
            ? { defaultPrinterName: d.defaultPrinterName }
            : {}),
          ...(d.thermalPrinterName !== undefined
            ? { thermalPrinterName: d.thermalPrinterName }
            : {}),
        },
      });
      return reply.send({ shop: updated });
    },
  );

  // â”€â”€ Upload / replace shop logo (owner / settings.manage) â”€â”€â”€
  app.post(
    '/my-shop/logo',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'settings.manage');
      if (!user) return;

      const file = await req.file();
      if (!file) {
        return reply.code(400).send({
          error: 'NO_FILE',
          message: 'Upload a file as "logo".',
        });
      }
      const allowed: Record<string, string> = {
        'image/png': 'png',
        'image/jpeg': 'jpg',
        'image/webp': 'webp',
      };
      const ext = allowed[file.mimetype];
      if (!ext) {
        return reply.code(400).send({
          error: 'BAD_MIME',
          message: 'Only PNG, JPEG, or WEBP allowed.',
        });
      }
      await fs.mkdir(LOGOS_DIR, { recursive: true });
      const filename = `${user.shopId}.${ext}`;
      for (const otherExt of Object.values(allowed)) {
        if (otherExt === ext) continue;
        await fs
          .rm(path.join(LOGOS_DIR, `${user.shopId}.${otherExt}`), {
            force: true,
          })
          .catch(() => {});
      }
      const buf = await file.toBuffer();
      if (buf.byteLength > 2 * 1024 * 1024) {
        return reply.code(413).send({
          error: 'TOO_LARGE',
          message: 'Max file size 2 MB.',
        });
      }
      await fs.writeFile(path.join(LOGOS_DIR, filename), buf);
      const logoUrl = `/uploads/shop-logos/${filename}`;
      const updated = await prisma.shop.update({
        where: { id: user.shopId },
        data: { logoUrl },
      });
      return reply.send({ shop: updated });
    },
  );
}
