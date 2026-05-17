import type { FastifyReply, FastifyRequest } from 'fastify';
import { prisma } from '../prisma.js';
import type { AuthPayload } from '../types.js';

/**
 * Ensures the request is from a shop user.
 * Returns the authenticated shop payload, or sends 403 and returns null.
 *
 * IMPORTANT: callers must early-return on null:
 *   const user = await requireShopUser(req, reply);
 *   if (!user) return;          // <— mandatory
 */
export async function requireShopUser(
  req: FastifyRequest,
  reply: FastifyReply,
): Promise<
  | (Extract<AuthPayload, { kind: 'shop' }> & { permissions: string[] })
  | null
> {
  const p = req.user;
  if (!p || p.kind !== 'shop') {
    reply.code(403).send({ error: 'FORBIDDEN' });
    return null;
  }
  const role = await prisma.role.findUnique({ where: { id: p.roleId } });
  if (!role) {
    reply.code(403).send({ error: 'FORBIDDEN' });
    return null;
  }
  return { ...p, permissions: role.permissions ?? [] };
}

/** Returns null and sends 403 if user lacks the given permission. */
export async function requirePermission(
  req: FastifyRequest,
  reply: FastifyReply,
  permission: string,
) {
  const user = await requireShopUser(req, reply);
  if (!user) return null;
  if (!user.permissions.includes(permission)) {
    reply.code(403).send({
      error: 'FORBIDDEN',
      message: `Missing permission: ${permission}`,
    });
    return null;
  }
  return user;
}

/**
 * Ensures the request is from a platform user (Super Admin / Platform Admin).
 * Returns the platform payload or null (after sending 403).
 *
 * IMPORTANT: callers must early-return on null:
 *   const platUser = await requirePlatform(req, reply, ['SUPER_ADMIN']);
 *   if (!platUser) return;     // <— mandatory; do NOT rely on reply.sent
 */
export async function requirePlatform(
  req: FastifyRequest,
  reply: FastifyReply,
  allowed: Array<'SUPER_ADMIN' | 'PLATFORM_ADMIN'> = [
    'SUPER_ADMIN',
    'PLATFORM_ADMIN',
  ],
): Promise<Extract<AuthPayload, { kind: 'platform' }> | null> {
  const p = req.user;
  if (!p || p.kind !== 'platform') {
    reply.code(403).send({ error: 'FORBIDDEN' });
    return null;
  }
  if (!allowed.includes(p.role)) {
    reply.code(403).send({ error: 'FORBIDDEN' });
    return null;
  }
  return p;
}
