import pg from 'pg';

const { Pool } = pg;

/**
 * Connection pool.
 *
 * `DATABASE_URL` is the only thing that changes between the sandbox, a VPS and
 * a managed Postgres. Everything else is derived.
 */
export const pool = new Pool({
  connectionString:
    process.env.DATABASE_URL ||
    'postgres://chainvibe:chainvibe@127.0.0.1:5432/chainvibe',
  max: Number(process.env.PG_POOL_MAX || 10),
  idleTimeoutMillis: 30_000,
  connectionTimeoutMillis: 10_000,
});

pool.on('error', (err) => {
  // A pool-level error is a lost connection, not a request failure. Log it and
  // let the pool replace the client; crashing the process here would take the
  // whole API down for one dropped socket.
  console.error('[pg] idle client error:', err.message);
});

/**
 * Run a query.
 */
export async function q(text, params = []) {
  const res = await pool.query(text, params);
  return res;
}

/**
 * Run a set of statements inside one transaction.
 *
 * The callback receives a dedicated client. If it throws, everything rolls
 * back — which is what makes "create spark + bump counter" atomic.
 */
export async function tx(fn) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const out = await fn(client);
    await client.query('COMMIT');
    return out;
  } catch (err) {
    try {
      await client.query('ROLLBACK');
    } catch {
      /* the connection is already gone; nothing to roll back */
    }
    throw err;
  } finally {
    client.release();
  }
}

/**
 * Run a query as a specific user, so the RLS policies apply.
 *
 * `set_config(..., false)` is session-scoped, which is what we want: the
 * setting must survive across the statements of one request but must not leak
 * to the next request that borrows this pooled connection. We therefore always
 * set it explicitly at the start of the request and reset it at the end.
 */
export async function qAs(userId, text, params = []) {
  const client = await pool.connect();
  try {
    await client.query('select set_config($1, $2, false)', [
      'app.current_user_id',
      userId ?? '',
    ]);
    const res = await client.query(text, params);
    return res;
  } finally {
    try {
      await client.query("select set_config('app.current_user_id', '', false)");
    } catch {
      /* connection already released by the pool on error */
    }
    client.release();
  }
}

export async function closePool() {
  await pool.end();
}
