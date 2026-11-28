import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import multer from 'multer';
import bcrypt from 'bcryptjs';
import { randomUUID } from 'node:crypto';
import { mkdirSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { pool, q, qAs } from './db.js';
import { attachUser, requireAuth, signToken, asUser } from './auth.js';

const here = dirname(fileURLToPath(import.meta.url));
const UPLOAD_DIR = process.env.UPLOAD_DIR || join(here, '..', 'uploads');
const PUBLIC_BASE = process.env.PUBLIC_BASE_URL || '';

if (!existsSync(UPLOAD_DIR)) mkdirSync(UPLOAD_DIR, { recursive: true });

const app = express();
app.disable('x-powered-by');
app.use(cors({ origin: process.env.CORS_ORIGIN || '*' }));
app.use(express.json({ limit: '1mb' }));
app.use(attachUser);

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const SPARK_SELECT = `
  s.id, s.creator_id, s.parent_spark_id, s.root_spark_id,
  s.media_url, s.media_type, s.caption,
  s.chain_count, s.like_count, s.created_at,
  json_build_object(
    'id', p.id, 'username', p.username, 'display_name', p.display_name,
    'avatar_url', p.avatar_url, 'bio', p.bio, 'impact_score', p.impact_score
  ) as creator
`;

const SPARK_FROM = `
  from public.sparks s
  join public.profiles p on p.id = s.creator_id
`;

/** Attach `liked_by_me` to a list of spark rows in one extra query. */
async function attachLikes(req, rows) {
  if (!rows.length) return rows;
  if (!req.userId) return rows.map((r) => ({ ...r, liked_by_me: false }));

  const ids = rows.map((r) => r.id);
  const res = await asUser(
    req,
    'select spark_id from public.likes where user_id = $1 and spark_id = any($2::uuid[])',
    [req.userId, ids],
  );
  const liked = new Set(res.rows.map((r) => r.spark_id));
  return rows.map((r) => ({ ...r, liked_by_me: liked.has(r.id) }));
}

function bad(res, code, message) {
  return res.status(code).json({ error: message });
}

/** Wrap an async handler so a rejected promise becomes a 500, not a hang. */
const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

// ---------------------------------------------------------------------------
// Health
// ---------------------------------------------------------------------------

app.get('/api/health', wrap(async (_req, res) => {
  const r = await q('select now() as now, version() as version');
  res.json({
    ok: true,
    service: 'chainvibe-api',
    version: '2.0.0',
    database: 'connected',
    server_time: r.rows[0].now,
    postgres: r.rows[0].version.split(' ').slice(0, 2).join(' '),
  });
}));

// ---------------------------------------------------------------------------
// Auth
// ---------------------------------------------------------------------------

app.post('/api/auth/signup', wrap(async (req, res) => {
  const email = String(req.body?.email || '').trim().toLowerCase();
  const password = String(req.body?.password || '');
  const displayName = String(req.body?.display_name || '').trim();

  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    return bad(res, 400, 'That email address does not look right');
  }
  if (password.length < 8) {
    return bad(res, 400, 'Password must be at least 8 characters');
  }

  const hash = await bcrypt.hash(password, 10);

  let userId;
  try {
    const r = await q(
      'insert into public.users (email, password_hash) values ($1, $2) returning id',
      [email, hash],
    );
    userId = r.rows[0].id;
  } catch (err) {
    if (err.code === '23505') return bad(res, 409, 'An account with that email already exists');
    throw err;
  }

  if (displayName) {
    // Must run with `app.current_user_id` set, or the profiles UPDATE policy
    // silently matches zero rows and the display name is dropped. `q()` alone
    // connects as the app role with no user context, which is exactly the
    // failure this replaces.
    await qAs(userId, 'update public.profiles set display_name = $1 where id = $2', [
      displayName.slice(0, 60),
      userId,
    ]);
  }

  const profile = await q('select * from public.profiles where id = $1', [userId]);
  res.status(201).json({ token: signToken(userId), profile: profile.rows[0] });
}));

app.post('/api/auth/login', wrap(async (req, res) => {
  const email = String(req.body?.email || '').trim().toLowerCase();
  const password = String(req.body?.password || '');

  const r = await q('select id, password_hash from public.users where lower(email) = $1', [email]);
  if (!r.rows.length) return bad(res, 401, 'Email or password is incorrect');

  const ok = await bcrypt.compare(password, r.rows[0].password_hash);
  if (!ok) return bad(res, 401, 'Email or password is incorrect');

  const profile = await q('select * from public.profiles where id = $1', [r.rows[0].id]);
  res.json({ token: signToken(r.rows[0].id), profile: profile.rows[0] });
}));

app.get('/api/auth/me', requireAuth, wrap(async (req, res) => {
  const r = await asUser(req, 'select * from public.profiles where id = $1', [req.userId]);
  if (!r.rows.length) return bad(res, 404, 'Profile not found');
  res.json(r.rows[0]);
}));

// ---------------------------------------------------------------------------
// Profiles
// ---------------------------------------------------------------------------

app.get('/api/profiles/:id', wrap(async (req, res) => {
  const r = await asUser(req, 'select * from public.profiles where id = $1', [req.params.id]);
  if (!r.rows.length) return bad(res, 404, 'No such creator');
  res.json(r.rows[0]);
}));

app.patch('/api/profiles/me', requireAuth, wrap(async (req, res) => {
  const patch = {};
  if (typeof req.body?.display_name === 'string') patch.display_name = req.body.display_name.slice(0, 60);
  if (typeof req.body?.bio === 'string') patch.bio = req.body.bio.slice(0, 300);
  if (typeof req.body?.avatar_url === 'string') patch.avatar_url = req.body.avatar_url;

  const keys = Object.keys(patch);
  if (!keys.length) return bad(res, 400, 'Nothing to update');

  const sets = keys.map((k, i) => `${k} = $${i + 2}`).join(', ');
  const r = await asUser(
    req,
    `update public.profiles set ${sets} where id = $1 returning *`,
    [req.userId, ...keys.map((k) => patch[k])],
  );
  res.json(r.rows[0]);
}));

// ---------------------------------------------------------------------------
// Feed
// ---------------------------------------------------------------------------

app.get('/api/feed', wrap(async (req, res) => {
  const followingOnly = req.query.tab === 'following';
  const limit = Math.min(Number(req.query.limit) || 20, 50);
  const offset = Math.max(Number(req.query.offset) || 0, 0);

  let rows;
  if (followingOnly) {
    if (!req.userId) return res.json([]);
    const r = await asUser(
      req,
      `select ${SPARK_SELECT} ${SPARK_FROM}
       where s.parent_spark_id is null
         and s.creator_id in (select following_id from public.follows where follower_id = $1)
       order by s.created_at desc
       limit $2 offset $3`,
      [req.userId, limit, offset],
    );
    rows = r.rows;
  } else {
    const r = await asUser(
      req,
      `select ${SPARK_SELECT} ${SPARK_FROM}
       where s.parent_spark_id is null
       order by s.created_at desc
       limit $1 offset $2`,
      [limit, offset],
    );
    rows = r.rows;
  }

  res.json(await attachLikes(req, rows));
}));

// ---------------------------------------------------------------------------
// Sparks
// ---------------------------------------------------------------------------

app.get('/api/sparks/:id', wrap(async (req, res) => {
  const r = await asUser(
    req,
    `select ${SPARK_SELECT} ${SPARK_FROM} where s.id = $1`,
    [req.params.id],
  );
  if (!r.rows.length) return bad(res, 404, 'That Spark does not exist');
  const [spark] = await attachLikes(req, r.rows);
  res.json(spark);
}));

app.get('/api/sparks/:id/chains', wrap(async (req, res) => {
  const r = await asUser(
    req,
    `select ${SPARK_SELECT} ${SPARK_FROM}
     where s.parent_spark_id = $1
     order by s.created_at desc`,
    [req.params.id],
  );
  res.json(await attachLikes(req, r.rows));
}));

/** The whole thread for a root, flat. The client assembles the tree. */
app.get('/api/sparks/:id/tree', wrap(async (req, res) => {
  const r = await asUser(
    req,
    `select ${SPARK_SELECT} ${SPARK_FROM}
     where s.id = $1 or s.root_spark_id = $1
     order by s.created_at asc`,
    [req.params.id],
  );
  res.json(await attachLikes(req, r.rows));
}));

app.get('/api/creators/:id/sparks', wrap(async (req, res) => {
  const limit = Math.min(Number(req.query.limit) || 30, 100);
  const r = await asUser(
    req,
    `select ${SPARK_SELECT} ${SPARK_FROM}
     where s.creator_id = $1
     order by s.created_at desc
     limit $2`,
    [req.params.id, limit],
  );
  res.json(await attachLikes(req, r.rows));
}));

app.post('/api/sparks', requireAuth, wrap(async (req, res) => {
  const mediaUrl = String(req.body?.media_url || '').trim();
  const mediaType = String(req.body?.media_type || 'video');
  const caption = req.body?.caption ? String(req.body.caption).slice(0, 500) : null;
  const parentId = req.body?.parent_spark_id || null;

  if (!mediaUrl) return bad(res, 400, 'A Spark needs media');
  if (!['video', 'audio', 'image'].includes(mediaType)) {
    return bad(res, 400, 'media_type must be video, audio or image');
  }

  const r = await asUser(
    req,
    `insert into public.sparks (creator_id, media_url, media_type, caption, parent_spark_id)
     values ($1, $2, $3, $4, $5)
     returning id`,
    [req.userId, mediaUrl, mediaType, caption, parentId],
  );

  const created = await asUser(
    req,
    `select ${SPARK_SELECT} ${SPARK_FROM} where s.id = $1`,
    [r.rows[0].id],
  );
  res.status(201).json({ ...created.rows[0], liked_by_me: false });
}));

app.delete('/api/sparks/:id', requireAuth, wrap(async (req, res) => {
  const r = await asUser(req, 'delete from public.sparks where id = $1 and creator_id = $2', [
    req.params.id,
    req.userId,
  ]);
  if (!r.rowCount) return bad(res, 404, 'Not found, or not yours');
  res.status(204).end();
}));

// ---------------------------------------------------------------------------
// Likes
// ---------------------------------------------------------------------------

app.post('/api/sparks/:id/like', requireAuth, wrap(async (req, res) => {
  await asUser(req, 'insert into public.likes (user_id, spark_id) values ($1, $2) on conflict do nothing', [
    req.userId,
    req.params.id,
  ]);
  const r = await asUser(req, 'select like_count from public.sparks where id = $1', [req.params.id]);
  res.json({ liked: true, like_count: r.rows[0]?.like_count ?? 0 });
}));

app.delete('/api/sparks/:id/like', requireAuth, wrap(async (req, res) => {
  await asUser(req, 'delete from public.likes where user_id = $1 and spark_id = $2', [
    req.userId,
    req.params.id,
  ]);
  const r = await asUser(req, 'select like_count from public.sparks where id = $1', [req.params.id]);
  res.json({ liked: false, like_count: r.rows[0]?.like_count ?? 0 });
}));

// ---------------------------------------------------------------------------
// Follows
// ---------------------------------------------------------------------------

app.post('/api/creators/:id/follow', requireAuth, wrap(async (req, res) => {
  if (req.params.id === req.userId) return bad(res, 400, 'You cannot follow yourself');
  await asUser(
    req,
    'insert into public.follows (follower_id, following_id) values ($1, $2) on conflict do nothing',
    [req.userId, req.params.id],
  );
  res.json({ following: true });
}));

app.delete('/api/creators/:id/follow', requireAuth, wrap(async (req, res) => {
  await asUser(req, 'delete from public.follows where follower_id = $1 and following_id = $2', [
    req.userId,
    req.params.id,
  ]);
  res.json({ following: false });
}));

app.get('/api/creators/:id/following', requireAuth, wrap(async (req, res) => {
  const r = await asUser(
    req,
    'select 1 from public.follows where follower_id = $1 and following_id = $2',
    [req.userId, req.params.id],
  );
  res.json({ following: r.rowCount > 0 });
}));

// ---------------------------------------------------------------------------
// Trending
// ---------------------------------------------------------------------------

app.get('/api/trending', wrap(async (req, res) => {
  const limit = Math.min(Number(req.query.limit) || 20, 50);

  const r = await asUser(
    req,
    `with roots as (
       select ${SPARK_SELECT} ${SPARK_FROM}
       where s.parent_spark_id is null
       order by s.chain_count desc, s.created_at desc
       limit $1
     ),
     agg as (
       select d.root_spark_id,
              count(*)::int as total_chains,
              count(distinct d.creator_id)::int as participants,
              max(d.created_at) as last_activity
       from public.sparks d
       where d.root_spark_id in (select id from roots)
         -- A root stores its own id in root_spark_id, so without this the
         -- original Spark counts itself as one of its own chains and every
         -- thread reads one higher than it is.
         and d.id <> d.root_spark_id
       group by d.root_spark_id
     )
     select r.*,
            coalesce(a.total_chains, 0) as total_chains,
            coalesce(a.participants, 0) as participants,
            coalesce(a.last_activity, r.created_at) as last_activity
     from roots r
     left join agg a on a.root_spark_id = r.id
     order by (coalesce(a.total_chains,0)::float
               / (1.0 + extract(epoch from (now() - coalesce(a.last_activity, r.created_at))) / 86400.0)) desc`,
    [limit],
  );

  res.json(await attachLikes(req, r.rows));
}));

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------

app.get('/api/notifications', requireAuth, wrap(async (req, res) => {
  const limit = Math.min(Number(req.query.limit) || 50, 100);
  const r = await asUser(
    req,
    `select n.id, n.recipient_id, n.actor_id, n.type, n.spark_id, n.is_read, n.created_at,
            json_build_object(
              'id', a.id, 'username', a.username, 'display_name', a.display_name,
              'avatar_url', a.avatar_url, 'impact_score', a.impact_score
            ) as actor,
            case when s.id is null then null else json_build_object(
              'id', s.id, 'media_url', s.media_url, 'media_type', s.media_type,
              'caption', s.caption, 'like_count', s.like_count, 'chain_count', s.chain_count
            ) end as spark
     from public.notifications n
     join public.profiles a on a.id = n.actor_id
     left join public.sparks s on s.id = n.spark_id
     where n.recipient_id = $1
     order by n.created_at desc
     limit $2`,
    [req.userId, limit],
  );
  res.json(r.rows);
}));

app.post('/api/notifications/read', requireAuth, wrap(async (req, res) => {
  const r = await asUser(
    req,
    'update public.notifications set is_read = true where recipient_id = $1 and is_read = false',
    [req.userId],
  );
  res.json({ marked: r.rowCount });
}));

// ---------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------

app.post('/api/sparks/:id/report', requireAuth, wrap(async (req, res) => {
  const reason = String(req.body?.reason || '').trim();
  if (!reason) return bad(res, 400, 'Tell us what is wrong');
  try {
    await asUser(
      req,
      'insert into public.reports (reporter_id, spark_id, reason) values ($1, $2, $3)',
      [req.userId, req.params.id, reason.slice(0, 500)],
    );
  } catch (err) {
    if (err.code === '23505') return bad(res, 409, 'You already reported this Spark');
    throw err;
  }
  res.status(201).json({ reported: true });
}));

// ---------------------------------------------------------------------------
// Media upload
// ---------------------------------------------------------------------------

const ALLOWED = {
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
  'image/gif': '.gif',
  'video/mp4': '.mp4',
  'video/quicktime': '.mov',
  'video/webm': '.webm',
  'audio/mpeg': '.mp3',
  'audio/mp4': '.m4a',
  'audio/aac': '.aac',
  'audio/wav': '.wav',
  'audio/webm': '.weba',
};

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 50 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    if (!ALLOWED[file.mimetype]) {
      return cb(new Error(`Unsupported file type: ${file.mimetype}`));
    }
    cb(null, true);
  },
});

app.post('/api/upload', requireAuth, upload.single('file'), wrap(async (req, res) => {
  if (!req.file) return bad(res, 400, 'No file received');

  const ext = ALLOWED[req.file.mimetype] || extname(req.file.originalname) || '.bin';
  const name = `${req.userId}/${Date.now()}-${randomUUID().slice(0, 8)}${ext}`;
  const dest = join(UPLOAD_DIR, name);

  mkdirSync(dirname(dest), { recursive: true });
  writeFileSync(dest, req.file.buffer);

  const url = `${PUBLIC_BASE}/media/${name}`;
  res.status(201).json({ url, path: name, size: req.file.size, mime: req.file.mimetype });
}));

// Static media. `immutable` is safe: every filename carries a timestamp+uuid.
app.use(
  '/media',
  express.static(UPLOAD_DIR, {
    maxAge: '365d',
    immutable: true,
    fallthrough: true,
  }),
);

// ---------------------------------------------------------------------------
// Errors
// ---------------------------------------------------------------------------

app.use((req, res) => {
  res.status(404).json({ error: `No route for ${req.method} ${req.path}` });
});

// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, _next) => {
  if (err instanceof multer.MulterError) {
    const msg = err.code === 'LIMIT_FILE_SIZE' ? 'File is larger than 50 MB' : err.message;
    return res.status(400).json({ error: msg });
  }
  if (err?.message?.startsWith('Unsupported file type')) {
    return res.status(400).json({ error: err.message });
  }
  console.error('[api]', err);
  res.status(500).json({ error: 'Something went wrong on our side' });
});

const PORT = Number(process.env.PORT || 8080);
if (import.meta.url === `file://${process.argv[1]}`) {
  app.listen(PORT, '0.0.0.0', () => {
    console.log(`ChainVibe API listening on :${PORT}`);
  });
}

export default app;
