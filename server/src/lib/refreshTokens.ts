import { createHash, randomUUID } from 'node:crypto';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import { prisma } from '../prisma.js';
import { config } from './config.js';
import type { AuthPayload } from '../types.js';

const REFRESH_EXPIRES = config.jwtRefreshExpires;

/** SHA-256 hex of the JWT — what we persist (never the token itself). */
function hashToken(jwt: string): string {
  return createHash('sha256').update(jwt).digest('hex');
}

/** Parse the duration string ("30d", "12h", "900s") to ms. */
function parseDurationMs(s: string): number {
  const m = /^(\d+)([smhd])$/.exec(s);
  if (!m) return 30 * 24 * 60 * 60 * 1000;
  const n = Number(m[1]);
  const mult: Record<string, number> = { s: 1e3, m: 6e4, h: 36e5, d: 864e5 };
  return n * mult[m[2]];
}

interface IssueOpts {
  payload: AuthPayload;
  subjectKind: 'shop' | 'platform';
  req: FastifyRequest;
}

/** Mint a fresh refresh token, persist a hashed copy, return the raw JWT. */
export async function issueRefreshToken(
  app: FastifyInstance,
  { payload, subjectKind, req }: IssueOpts,
): Promise<string> {
  // Add a random `jti` so two tokens minted in the same second still differ.
  const jwt = app.jwt.sign(
    { ...payload, jti: randomUUID() },
    { expiresIn: REFRESH_EXPIRES },
  );
  const expiresAt = new Date(Date.now() + parseDurationMs(REFRESH_EXPIRES));
  await prisma.refreshToken.create({
    data: {
      tokenHash: hashToken(jwt),
      subjectId: payload.sub,
      subjectKind,
      userAgent: req.headers['user-agent']?.slice(0, 200) ?? null,
      ip: req.ip?.slice(0, 64) ?? null,
      expiresAt,
    },
  });
  return jwt;
}

interface RotateResult {
  newRefreshToken: string;
}

/**
 * Verify the presented refresh token, revoke it, mint a fresh one.
 * Detects replay: if the presented token was already revoked, we revoke ALL
 * of that subject's outstanding tokens (assume compromise).
 */
export async function rotateRefreshToken(
  app: FastifyInstance,
  presentedJwt: string,
  payload: AuthPayload,
  subjectKind: 'shop' | 'platform',
  req: FastifyRequest,
): Promise<RotateResult | null> {
  const tokenHash = hashToken(presentedJwt);
  const existing = await prisma.refreshToken.findUnique({
    where: { tokenHash },
  });
  if (!existing) {
    // Token signature is valid but we never issued it (or DB was reset). Reject.
    return null;
  }
  if (existing.subjectId !== payload.sub || existing.subjectKind !== subjectKind) {
    // JWT subject doesn't match what we recorded — nuke and reject.
    await prisma.refreshToken.deleteMany({ where: { tokenHash } });
    return null;
  }
  if (existing.revokedAt) {
    // Replay attempt — revoke every still-valid token for this subject.
    await prisma.refreshToken.updateMany({
      where: {
        subjectId: existing.subjectId,
        subjectKind: existing.subjectKind,
        revokedAt: null,
      },
      data: { revokedAt: new Date() },
    });
    return null;
  }
  if (existing.expiresAt < new Date()) {
    return null;
  }

  // Mint the replacement first so we can record the link.
  const newJwt = await issueRefreshToken(app, {
    payload,
    subjectKind,
    req,
  });
  const newRow = await prisma.refreshToken.findUnique({
    where: { tokenHash: hashToken(newJwt) },
  });
  await prisma.refreshToken.update({
    where: { tokenHash },
    data: { revokedAt: new Date(), replacedById: newRow?.id ?? null },
  });
  return { newRefreshToken: newJwt };
}

/** Revoke every outstanding refresh token for a subject (logout / pwd change). */
export async function revokeAllForSubject(
  subjectId: string,
  subjectKind: 'shop' | 'platform',
): Promise<void> {
  await prisma.refreshToken.updateMany({
    where: { subjectId, subjectKind, revokedAt: null },
    data: { revokedAt: new Date() },
  });
}

/** Revoke a single refresh token (logout from this device). */
export async function revokeRefreshToken(presentedJwt: string): Promise<void> {
  const tokenHash = hashToken(presentedJwt);
  await prisma.refreshToken.updateMany({
    where: { tokenHash, revokedAt: null },
    data: { revokedAt: new Date() },
  });
}
