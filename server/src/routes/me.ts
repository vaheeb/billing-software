import type { FastifyInstance } from 'fastify';
import { prisma } from '../prisma.js';

export async function meRoutes(app: FastifyInstance) {
  /**
   * GET /me  — requires a valid access token.
   * Returns the current user's full profile (platform or shop).
   */
  app.get('/me', { onRequest: [app.authenticate] }, async (req, reply) => {
    const payload = req.user;

    if (payload.kind === 'platform') {
      const u = await prisma.platformUser.findUnique({
        where: { id: payload.sub },
      });
      if (!u) return reply.code(404).send({ error: 'NOT_FOUND' });
      return reply.send({
        id: u.id,
        name: u.name,
        phone: u.phone,
        email: u.email,
        kind: 'platform',
        role: u.role,
      });
    }

    // shop user
    const u = await prisma.user.findUnique({
      where: { id: payload.sub },
      include: {
        role: true,
        shop: {
          select: {
            id: true,
            name: true,
            logoUrl: true,
            shopType: true,
            subscriptionStatus: true,
            subscriptionUntil: true,
          },
        },
        primaryBranch: { select: { id: true, name: true, code: true } },
      },
    });
    if (!u) return reply.code(404).send({ error: 'NOT_FOUND' });
    return reply.send({
      id: u.id,
      name: u.name,
      phone: u.phone,
      email: u.email,
      kind: 'shop',
      shop: u.shop,
      branch: u.primaryBranch,
      role: {
        id: u.role.id,
        name: u.role.name,
        type: u.role.type,
        permissions: u.role.permissions,
      },
    });
  });
}
