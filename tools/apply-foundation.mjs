import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import pg from 'pg';

// One-time bootstrap. Uses database credentials, independent of CLI login.
const env = parseEnv(readFileSync(new URL('../apps/api/.env', import.meta.url), 'utf8'));
const target = new URL(env.DATABASE_URL);
const expectedHost = 'db.loasrjnvhsalzwcinucl.supabase.co';
if (target.hostname !== expectedHost || target.pathname !== '/postgres') {
  throw new Error('Expected the Money Manager database');
}
if (!env.DATABASE_CA_CERT_PATH) throw new Error('Database CA certificate is required');
const apply = process.argv.includes('--apply');
const version = '20261009000100';
const name = 'financial_foundation';
const sql = readFileSync(new URL(`../supabase/migrations/${version}_${name}.sql`, import.meta.url), 'utf8');
const client = new pg.Client({
  connectionString: env.DATABASE_URL,
  ssl: { rejectUnauthorized: true, ca: readFileSync(env.DATABASE_CA_CERT_PATH, 'utf8') },
  connectionTimeoutMillis: 5000,
  query_timeout: 30000,
});
try {
  await client.connect();
  await client.query('BEGIN');
  await client.query("SET LOCAL lock_timeout = '5s'");
  await client.query('SELECT pg_advisory_xact_lock(20261009)');
  const tables = await client.query('SELECT tablename FROM pg_tables WHERE schemaname=$1', ['public']);
  if (tables.rows.length) throw new Error('PUBLIC_SCHEMA_NOT_EMPTY');
  await client.query(sql);
  // Preserve the standard Supabase migration history for subsequent CLI operations.
  await client.query('CREATE SCHEMA IF NOT EXISTS supabase_migrations');
  await client.query(`CREATE TABLE IF NOT EXISTS supabase_migrations.schema_migrations
    (version text PRIMARY KEY, statements text[], name text)`);
  await client.query(`INSERT INTO supabase_migrations.schema_migrations(version, statements, name)
    VALUES ($1,$2,$3)`, [version, [sql], name]);
  const result = await client.query(`SELECT tablename, rowsecurity FROM pg_tables
    WHERE schemaname=$1 ORDER BY tablename`, ['public']);
  if (result.rows.length !== 7 || result.rows.some((row) => !row.rowsecurity)) {
    throw new Error('RLS_VERIFICATION_FAILED');
  }
  await client.query(apply ? 'COMMIT' : 'ROLLBACK');
  console.log(JSON.stringify({
    status: apply ? 'applied' : 'validated_and_rolled_back',
    version,
    tables: result.rows,
  }));
} catch (error) {
  await client.query('ROLLBACK').catch(() => {});
  console.error(JSON.stringify({ status: 'failed', code: error.code ?? error.message }));
  process.exitCode = 1;
} finally {
  await client.end();
}
