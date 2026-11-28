import jwt from 'jsonwebtoken';
import { qAs } from './db.js';

const SECRET = process.env.JWT_SECRET || 'dev-only-insecure-secret-change-me';
const TTL = process.env.JWT_TTL || '30d';

if (!process.env.JWT_SECRET && process.env.NODE_ENV === 'production') {
  // Refusing to boot is the right failure: a production API signing tokens
  // with a known default secret is worse than being down.
  throw new Error('JWT_SECRET must be set in production');
}

export function signToken(userId) {
  return jwt.sign({ sub: userId }, SECRET, { expiresIn: TTL });
}

export function verifyToken(token) {
  try {
    const payload = jwt.verify(token, SECRET);
    return payload.sub ?? null;
  } catch {
    return null;
  }
}

/**
 * Attach `req.userId` when a valid bearer token is present.
 *
 * Never rejects — routes that require a user call `requireAuth` themselves.
 * That split is what lets the feed be readable while posting is not.
 */
export function attachUser(req, _res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7).trim() : null;
  req.userId = token ? verifyToken(token) : null;
  next();
}

export function requireAuth(req, res, next) {
  if (!req.userId) {
    return res.status(401).json({ error: 'Sign in to do that' });
  }
  next();
}

/**
 * Run a query with RLS scoped to the caller.
 *
 * Every data access in the routes goes through this, so the policies in
 * 001_schema.sql are always in force rather than only on some paths.
 */
export function asUser(req, text, params = []) {
  return qAs(req.userId, text, params);
}
