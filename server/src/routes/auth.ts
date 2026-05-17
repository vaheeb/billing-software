import type { FastifyInstance } from 'fastify';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { prisma } from '../prisma.js';
import type { AuthPayload } from '../types.js';
import { config } from '../lib/config.js';
import {
  issueRefreshToken,
  revokeRefreshToken,
  rotateRefreshToken,
} from '../lib/refreshTokens.js';

const loginBody = z.object({
  phone: z.string().min(4).max(20),
  password: z.string().min(1).max(128),
});

export async function authRoutes(app: FastifyInstance) {
  /**
   * POST /auth/login
   * Body: { phone, password }
   * Tries platform users first, then shop users.
   * Returns: { accessToken, refreshToken, user }
   */
  app.post('/auth/login', {
    // Stricter brute-force defence: 10 attempts/IP/minute.
    config: {
      rateLimit: {
        max: 10,
        timeWindow: '1 minute',
        keyGenerator: (req: any) => `ip:${req.ip}`,
      },
    },
  }, async (req, reply) => {
    const parsed = loginBody.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: 'INVALID_INPUT',
        message: 'Phone and password are required.',
      });
    }
    const { phone, password } = parsed.data;

    // ─── Try platform user ─────────────────────────────
    const platformUser = await prisma.platformUser.findUnique({
      where: { phone },
    });
    if (platformUser && platformUser.active) {
      const ok = await bcrypt.compare(password, platformUser.passwordHash);
      if (ok) {
        const payload: AuthPayload = {
          kind: 'platform',
          sub: platformUser.id,
          role: platformUser.role as 'SUPER_ADMIN' | 'PLATFORM_ADMIN',
        };
        const accessToken = app.jwt.sign(payload, {
          expiresIn: config.jwtAccessExpires,
        });
        const refreshToken = await issueRefreshToken(app, {
          payload,
          subjectKind: 'platform',
          req,
        });
        return reply.send({
          accessToken,
          refreshToken,
          user: {
            id: platformUser.id,
            name: platformUser.name,
            phone: platformUser.phone,
            email: platformUser.email,
            kind: 'platform',
            role: platformUser.role,
          },
        });
      }
    }

    // ─── Try shop user ─────────────────────────────────
    const shopUser = await prisma.user.findFirst({
      where: { phone, active: true },
      include: {
        role: true,
        shop: {
          select: {
            id: true,
            name: true,
            logoUrl: true,
            shopType: true,
            subscriptionStatus: true,
          },
        },
        primaryBranch: { select: { id: true, name: true, code: true } },
      },
    });
    if (shopUser) {
      const ok = await bcrypt.compare(password, shopUser.passwordHash);
      if (ok) {
        const payload: AuthPayload = {
          kind: 'shop',
          sub: shopUser.id,
          shopId: shopUser.shopId,
          roleId: shopUser.roleId,
        };
        const accessToken = app.jwt.sign(payload, {
          expiresIn: config.jwtAccessExpires,
        });
        const refreshToken = await issueRefreshToken(app, {
          payload,
          subjectKind: 'shop',
          req,
        });
        return reply.send({
          accessToken,
          refreshToken,
          user: {
            id: shopUser.id,
            name: shopUser.name,
            phone: shopUser.phone,
            email: shopUser.email,
            kind: 'shop',
            shop: shopUser.shop,
            branch: shopUser.primaryBranch,
            role: {
              id: shopUser.role.id,
              name: shopUser.role.name,
              type: shopUser.role.type,
              permissions: shopUser.role.permissions,
            },
          },
        });
      }
    }

    // Constant generic error so we don't leak whether the phone exists.
    return reply.code(401).send({
      error: 'INVALID_CREDENTIALS',
      message: 'Phone number or password is incorrect.',
    });
  });

  /**
   * POST /auth/refresh
   * Body: { refreshToken }
   * Verifies + rotates the refresh token. Returns a fresh access AND refresh
   * token. The old refresh token is revoked; presenting it again triggers a
   * full revoke of every outstanding token for that subject (replay guard).
   */
  app.post('/auth/refresh', async (req, reply) => {
    const body = z
      .object({ refreshToken: z.string().min(20).max(4096) })
      .safeParse(req.body);
    if (!body.success) {
      return reply.code(400).send({ error: 'INVALID_INPUT' });
    }
    let decoded: AuthPayload & { iat?: number; exp?: number; jti?: string };
    try {
      decoded = app.jwt.verify<AuthPayload & { iat?: number; exp?: number; jti?: string }>(
        body.data.refreshToken,
      );
    } catch {
      return reply.code(401).send({ error: 'INVALID_TOKEN' });
    }
    const { iat: _i, exp: _e, jti: _j, ...rest } = decoded;
    const subjectKind = rest.kind === 'platform' ? 'platform' : 'shop';

    const rotation = await rotateRefreshToken(
      app,
      body.data.refreshToken,
      rest as AuthPayload,
      subjectKind,
      req,
    );
    if (!rotation) {
      return reply.code(401).send({ error: 'INVALID_TOKEN' });
    }
    const accessToken = app.jwt.sign(rest as AuthPayload, {
      expiresIn: config.jwtAccessExpires,
    });
    return reply.send({
      accessToken,
      refreshToken: rotation.newRefreshToken,
    });
  });

  /**
   * POST /auth/logout
   * Body: { refreshToken }  ← optional; revokes just this device.
   * Header: Authorization: Bearer <access>  ← required.
   * If `everywhere: true`, revokes ALL of the user's outstanding tokens.
   */
  app.post(
    '/auth/logout',
    { onRequest: [app.authenticate] },
    async (req, reply) => {
      const body = z
        .object({
          refreshToken: z.string().min(20).max(4096).optional(),
          everywhere: z.boolean().optional().default(false),
        })
        .safeParse(req.body ?? {});
      if (!body.success) return reply.code(400).send({ error: 'INVALID_INPUT' });

      const user = req.user;
      if (body.data.everywhere && user) {
        const subjectKind = user.kind === 'platform' ? 'platform' : 'shop';
        const { revokeAllForSubject } = await import(
          '../lib/refreshTokens.js'
        );
        await revokeAllForSubject(user.sub, subjectKind);
      } else if (body.data.refreshToken) {
        await revokeRefreshToken(body.data.refreshToken);
      }
      return reply.send({ ok: true });
    },
  );
}
