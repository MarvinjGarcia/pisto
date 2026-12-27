import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import pg from 'pg';

const env = parseEnv(readFileSync(new URL('../apps/api/.env', import.meta.url), 'utf8'));
const target = new URL(env.DATABASE_URL);
const project = 'loasrjnvhsalzwcinucl';
const direct = target.hostname === `db.${project}.supabase.co` && target.username === 'postgres';
const pooler =
  target.hostname.endsWith('.pooler.supabase.com') && target.username === `postgres.${project}`;
if ((!direct && !pooler) || target.pathname !== '/postgres') {
  throw new Error('Expected the Money Manager project database');
}
const client = new pg.Client({
  connectionString: env.DATABASE_URL,
  ssl: {
    rejectUnauthorized: true,
    ...(env.DATABASE_CA_CERT_PATH
      ? { ca: readFileSync(env.DATABASE_CA_CERT_PATH, 'utf8') }
      : {}),
  },
  connectionTimeoutMillis: 5000,
});
try {
  await client.connect();
  await client.query('SELECT 1');
  const tables = await client.query(
    'SELECT tablename FROM pg_tables WHERE schemaname = $1 ORDER BY tablename',
    ['public'],
  );
  console.log(JSON.stringify({ connected: true, tables: tables.rows.map((r) => r.tablename) }));
} catch (error) {
  console.error(JSON.stringify({ connected: false, code: error.code ?? 'CONNECTION_FAILED' }));
  process.exitCode = 1;
} finally {
  await client.end();
}
