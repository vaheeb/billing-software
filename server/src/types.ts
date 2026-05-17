import '@fastify/jwt';
import type { FastifyReply, FastifyRequest } from 'fastify';

declare module 'fastify' {
  interface FastifyInstance {
    authenticate: (req: FastifyRequest, reply: FastifyReply) => Promise<void>;
  }
}

// Payload for JWTs we issue.
// - For platform users (super admin / platform admin): `kind: 'platform'`
// - For shop users (owner / cashier / etc):             `kind: 'shop'`
export type AuthPayload =
  | {
      kind: 'platform';
      sub: string;      // PlatformUser.id
      role: 'SUPER_ADMIN' | 'PLATFORM_ADMIN';
      jti?: string;     // unique-per-token id (used by refresh rotation)
      iat?: number;
      exp?: number;
    }
  | {
      kind: 'shop';
      sub: string;      // User.id
      shopId: string;
      roleId: string;
      jti?: string;     // unique-per-token id (used by refresh rotation)
      iat?: number;
      exp?: number;
    };

declare module '@fastify/jwt' {
  interface FastifyJWT {
    payload: AuthPayload;
    user: AuthPayload;
  }
}
