// Read-only diagnostics. Emits timings/counts, never financial data or IDs.
// Run after building the API: node tools/diagnose-home.mjs
import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import pg from 'pg';
import { AccountsService } from '../apps/api/dist/accounts/accounts.service.js';
import { StatisticsService } from '../apps/api/dist/statistics/statistics.service.js';
import { TransactionsService } from '../apps/api/dist/transactions/transactions.service.js';

const env = parseEnv(readFileSync(new URL('../apps/api/.env', import.meta.url), 'utf8'));
const target = new URL(env.DATABASE_URL);
const project = 'loasrjnvhsalzwcinucl';
const direct = target.hostname === `db.${project}.supabase.co` && target.username === 'postgres';
const pooler = target.hostname.endsWith('.pooler.supabase.com') && target.username === `postgres.${project}`;
if ((!direct && !pooler) || target.pathname !== '/postgres')
  throw new Error('Expected the Money Manager project database');
const client = new pg.Client({
  connectionString: env.DATABASE_URL,
  ssl: { rejectUnauthorized: true, ...(env.DATABASE_CA_CERT_PATH ? { ca: readFileSync(env.DATABASE_CA_CERT_PATH, 'utf8') } : {}) },
  connectionTimeoutMillis: 5000,
  statement_timeout: 4000,
  options: '-c default_transaction_read_only=on',
});
try {
  await client.connect();
  const largest = (await client.query(`SELECT workspace_id, count(*)::int AS count
    FROM public.financial_transactions GROUP BY workspace_id ORDER BY count(*) DESC LIMIT 1`)).rows[0];
  if (!largest) throw new Error('No workspace to diagnose');
  const owner = (await client.query("SELECT user_id FROM public.workspace_members WHERE workspace_id=$1 AND role='owner' LIMIT 1", [largest.workspace_id])).rows[0]?.user_id;
  if (!owner) throw new Error('No owner');
  console.log(JSON.stringify({ movements: largest.count }));
  const database = { withUser: async (user, operation) => {
    await client.query('BEGIN READ ONLY');
    try {
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [user]);
      return await operation(client);
    } finally { await client.query('ROLLBACK'); }
  } };
  const accounts = new AccountsService(database);
  const stats = new StatisticsService(database);
  const transactions = new TransactionsService(database);
  const today = new Date().toISOString().slice(0, 10);
  const from = new Date(Date.parse(today) - 29 * 86400000).toISOString().slice(0, 10);
  const tasks = {
    accounts: () => accounts.list(owner, largest.workspace_id),
    month: () => stats.report(owner, largest.workspace_id, { from: today.slice(0, 8) + '01', to: today, granularity: 'month', compare: 'previous' }),
    days: () => stats.report(owner, largest.workspace_id, { from, to: today, granularity: 'day' }),
    balance: () => stats.balanceSeries(owner, largest.workspace_id, { from, to: today, granularity: 'day' }),
    recent: () => transactions.list(owner, largest.workspace_id, { limit: 5, offset: 0, includeCancelled: false }),
  };
  for (const [name, run] of Object.entries(tasks)) {
    const start = performance.now();
    try {
      await run();
      console.log(JSON.stringify({ name, ms: Math.round(performance.now() - start), status: 'ok' }));
    } catch (error) {
      console.log(JSON.stringify({ name, ms: Math.round(performance.now() - start), status: 'failed', code: /^[A-Z0-9_]+$/.test(error.code ?? '') ? error.code : 'QUERY_FAILED' }));
    }
  }
} catch (error) {
  console.error(JSON.stringify({ status: 'unavailable', code: /^[A-Z0-9_]+$/.test(error.code ?? '') ? error.code : 'CONNECTION_FAILED' }));
  process.exitCode = 1;
} finally { await client.end(); }
