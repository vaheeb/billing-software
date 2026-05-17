import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { ulid } from 'ulid';
import { PartnerStatus } from '@prisma/client';
import { prisma } from '../prisma.js';
import { requirePermission, requireShopUser } from '../lib/permissions.js';

export async function partnerRoutes(app: FastifyInstance) {
  // ── Look up a shop by owner phone (to send request) ──────────
  app.get(
    '/partners/lookup',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.manage');
      if (!user) return;
      const q = (req.query ?? {}) as { phone?: string };
      if (!q.phone || q.phone.length < 6) {
        return reply.code(400).send({ error: 'PHONE_REQUIRED' });
      }
      const shop = await prisma.shop.findFirst({
        where: { ownerPhone: q.phone, id: { not: user.shopId } },
        select: {
          id: true,
          name: true,
          logoUrl: true,
          shopType: true,
          ownerName: true,
          ownerPhone: true,
          city: true,
        },
      });
      if (!shop) return reply.code(404).send({ error: 'NOT_FOUND' });

      const existing = await prisma.partnerLink.findUnique({
        where: {
          ownerShopId_viewerShopId: {
            ownerShopId: shop.id,
            viewerShopId: user.shopId,
          },
        },
      });
      return reply.send({ shop, existingLink: existing });
    },
  );

  // ── Create a request ("I want to view THEIR stock") ──────────
  const createBody = z.object({
    ownerShopId: z.string().min(1),
    message: z.string().optional(),
  });
  app.post(
    '/partners/requests',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.manage');
      if (!user) return;
      const parsed = createBody.safeParse(req.body);
      if (!parsed.success)
        return reply.code(400).send({ error: 'INVALID_INPUT' });

      if (parsed.data.ownerShopId === user.shopId) {
        return reply.code(400).send({
          error: 'SELF_NOT_ALLOWED',
          message: 'You cannot request access to your own shop.',
        });
      }
      const target = await prisma.shop.findUnique({
        where: { id: parsed.data.ownerShopId },
      });
      if (!target) return reply.code(404).send({ error: 'SHOP_NOT_FOUND' });

      // If a link already exists and is ACTIVE/PENDING, don't duplicate
      const existing = await prisma.partnerLink.findUnique({
        where: {
          ownerShopId_viewerShopId: {
            ownerShopId: target.id,
            viewerShopId: user.shopId,
          },
        },
      });
      if (existing && existing.status === 'ACTIVE') {
        return reply.code(409).send({
          error: 'ALREADY_ACTIVE',
          link: existing,
        });
      }
      if (existing && existing.status === 'PENDING') {
        return reply.code(409).send({
          error: 'ALREADY_PENDING',
          link: existing,
        });
      }

      // Re-request: flip prior rejected/revoked back to PENDING
      const link = existing
        ? await prisma.partnerLink.update({
            where: { id: existing.id },
            data: {
              status: 'PENDING',
              requestMessage: parsed.data.message ?? null,
              requestedById: user.sub,
              requestedAt: new Date(),
              approvedById: null,
              approvedAt: null,
              revokedById: null,
              revokedAt: null,
              revokedSide: null,
            },
          })
        : await prisma.partnerLink.create({
            data: {
              id: ulid(),
              ownerShopId: target.id,
              viewerShopId: user.shopId,
              status: 'PENDING',
              requestMessage: parsed.data.message ?? null,
              requestedById: user.sub,
            },
          });
      return reply.code(201).send({ link });
    },
  );

  // ── Outgoing (shops I've requested to view) ──────────────────
  app.get(
    '/partners/outgoing',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requireShopUser(req, reply);
      if (!user) return;
      const links = await prisma.partnerLink.findMany({
        where: { viewerShopId: user.shopId },
        orderBy: [{ status: 'asc' }, { updatedAt: 'desc' }],
        include: {
          ownerShop: {
            select: {
              id: true,
              name: true,
              logoUrl: true,
              shopType: true,
              ownerName: true,
              ownerPhone: true,
              city: true,
            },
          },
          requestedBy: { select: { id: true, name: true } },
          approvedBy: { select: { id: true, name: true } },
        },
      });
      return reply.send({ links });
    },
  );

  // ── Incoming (shops asking to view mine) ─────────────────────
  app.get(
    '/partners/incoming',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.manage');
      if (!user) return;
      const links = await prisma.partnerLink.findMany({
        where: { ownerShopId: user.shopId },
        orderBy: [{ status: 'asc' }, { updatedAt: 'desc' }],
        include: {
          viewerShop: {
            select: {
              id: true,
              name: true,
              logoUrl: true,
              shopType: true,
              ownerName: true,
              ownerPhone: true,
              city: true,
            },
          },
          requestedBy: { select: { id: true, name: true } },
        },
      });
      return reply.send({ links });
    },
  );

  // ── Approve incoming request ────────────────────────────────
  app.patch(
    '/partners/:id/approve',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const link = await prisma.partnerLink.findFirst({
        where: { id, ownerShopId: user.shopId },
      });
      if (!link) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (link.status !== 'PENDING') {
        return reply
          .code(400)
          .send({ error: 'NOT_PENDING', message: 'Already reviewed.' });
      }
      const updated = await prisma.partnerLink.update({
        where: { id },
        data: {
          status: 'ACTIVE',
          approvedById: user.sub,
          approvedAt: new Date(),
        },
      });
      return reply.send({ link: updated });
    },
  );

  // ── Reject incoming request ─────────────────────────────────
  app.patch(
    '/partners/:id/reject',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const link = await prisma.partnerLink.findFirst({
        where: { id, ownerShopId: user.shopId },
      });
      if (!link) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (link.status !== 'PENDING') {
        return reply.code(400).send({ error: 'NOT_PENDING' });
      }
      const updated = await prisma.partnerLink.update({
        where: { id },
        data: {
          status: 'REJECTED',
          approvedById: user.sub,
          approvedAt: new Date(),
        },
      });
      return reply.send({ link: updated });
    },
  );

  // ── Revoke (either side) ────────────────────────────────────
  app.patch(
    '/partners/:id/revoke',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.manage');
      if (!user) return;
      const { id } = req.params as { id: string };
      const link = await prisma.partnerLink.findFirst({
        where: {
          id,
          OR: [
            { ownerShopId: user.shopId },
            { viewerShopId: user.shopId },
          ],
        },
      });
      if (!link) return reply.code(404).send({ error: 'NOT_FOUND' });
      if (link.status === 'REVOKED' || link.status === 'REJECTED') {
        return reply
          .code(400)
          .send({ error: 'ALREADY_INACTIVE', link });
      }
      const side = link.ownerShopId === user.shopId ? 'OWNER' : 'VIEWER';
      const updated = await prisma.partnerLink.update({
        where: { id },
        data: {
          status: 'REVOKED',
          revokedById: user.sub,
          revokedAt: new Date(),
          revokedSide: side,
        },
      });
      return reply.send({ link: updated });
    },
  );

  // ── View partner's stock (wholesale-only, no cost) ──────────
  app.get(
    '/partners/:id/stock',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const user = await requirePermission(req, reply, 'partners.view');
      if (!user) return;
      const { id } = req.params as { id: string };
      const link = await prisma.partnerLink.findFirst({
        where: { id, viewerShopId: user.shopId, status: 'ACTIVE' },
        include: {
          ownerShop: {
            select: {
              id: true,
              name: true,
              logoUrl: true,
              ownerName: true,
              ownerPhone: true,
              city: true,
            },
          },
        },
      });
      if (!link) {
        return reply.code(403).send({
          error: 'NO_ACCESS',
          message: 'You do not have active access to this shop.',
        });
      }

      const products = await prisma.product.findMany({
        where: { shopId: link.ownerShopId, active: true },
        orderBy: [{ category: 'asc' }, { name: 'asc' }],
        select: {
          id: true,
          sku: true,
          name: true,
          brand: true,
          model: true,
          category: true,
          barcode: true,
          isSerialized: true,
          // ⚠️ only wholesalePrice — never unitPrice or costPrice
          wholesalePrice: true,
          _count: { select: { phoneItems: true, branchStock: true } },
        },
      });

      // Units in stock per product (for serialized phones)
      const products2 = await Promise.all(
        products.map(async (p) => {
          let inStock = 0;
          if (p.isSerialized) {
            inStock = await prisma.phoneItem.count({
              where: { productId: p.id, status: 'IN_STOCK' },
            });
          } else {
            const agg = await prisma.branchStock.aggregate({
              where: { productId: p.id },
              _sum: { quantity: true },
            });
            inStock = agg._sum.quantity ?? 0;
          }
          return {
            id: p.id,
            sku: p.sku,
            name: p.name,
            brand: p.brand,
            model: p.model,
            category: p.category,
            barcode: p.barcode,
            isSerialized: p.isSerialized,
            wholesalePrice: p.wholesalePrice,
            inStock,
          };
        }),
      );

      return reply.send({
        partner: link.ownerShop,
        products: products2,
      });
    },
  );
}
