import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { pool } from './db.js';

const here = dirname(fileURLToPath(import.meta.url));
const sqlDir = join(here, '..', 'sql');

/**
 * Apply every .sql file in sql/ in filename order.
 *
 * The schema is written to be idempotent (IF NOT EXISTS / CREATE OR REPLACE /
 * DROP POLICY IF EXISTS), so re-running is safe and is how a deploy picks up a
 * new migration.
 */
export async function migrate() {
  const files = readdirSync(sqlDir)
    .filter((f) => f.endsWith('.sql'))
    .sort();

  for (const file of files) {
    const sql = readFileSync(join(sqlDir, file), 'utf8');
    process.stdout.write(`  applying ${file} ... `);
    await pool.query(sql);
    console.log('ok');
  }
  console.log(`\n${files.length} migration file(s) applied.`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  migrate()
    .then(() => pool.end())
    .catch((err) => {
      console.error('migration failed:', err.message);
      process.exit(1);
    });
}
