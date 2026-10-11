import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { createHash, randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import pg from 'pg';
import { resetFinancialData, snapshotTables, defaultCategories } from './database-maintenance.mjs';

const project = 'loasrjnvhsalzwcinucl';
const args = process.argv.slice(2);
const keepUser = args.find(value => value.startsWith('--keep-user='))?.slice(12);
const apply = args.includes('--apply');
if (!keepUser || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(keepUser)) throw new Error('Supply --keep-user=UUID');
if (apply && !args.includes(`--confirm=${project}`)) throw new Error('Explicit project confirmation required');
const env = parseEnv(readFileSync(new URL('../apps/api/.env', import.meta.url), 'utf8'));
const url = new URL(env.DATABASE_URL);
if (url.pathname !== '/postgres' || !(url.hostname === `db.${project}.supabase.co` ||
    (url.hostname.endsWith('.pooler.supabase.com') && decodeURIComponent(url.username) === `postgres.${project}`))) throw new Error('WRONG_PROJECT');
if (!env.DATABASE_CA_CERT_PATH) throw new Error('Verified database TLS required');
const db = new pg.Client({ connectionString: env.DATABASE_URL, ssl: { rejectUnauthorized: true, ca: readFileSync(env.DATABASE_CA_CERT_PATH, 'utf8') }, connectionTimeoutMillis: 10000, query_timeout: 30000 });
let backupPath;
try {
  await db.connect();
  await db.query(apply ? 'BEGIN ISOLATION LEVEL SERIALIZABLE' : 'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
  await db.query("SET LOCAL lock_timeout='5s'");
  if (apply) {
    await db.query('LOCK TABLE auth.users IN SHARE MODE');
    await db.query(`LOCK TABLE ${snapshotTables.map(table => `public.${table}`).join(',')} IN SHARE ROW EXCLUSIVE MODE`);
  }
  const tables = (await db.query("SELECT tablename FROM pg_tables WHERE schemaname='public'")).rows.map(row => row.tablename).sort();
  if (JSON.stringify(tables) !== JSON.stringify([...snapshotTables].sort())) throw new Error('UNKNOWN_PUBLIC_TABLES_ABORT');
  const users = (await db.query('SELECT id FROM auth.users')).rows;
  if (users.length !== 1 || users[0].id !== keepUser) throw new Error('EXPECTED_SINGLE_CONFIRMED_USER');
  const snapshot = {};
  const counts = {};
  for (const table of snapshotTables) {
    // row_to_json retains timestamptz precision; bigint stays an exact string.
    snapshot[table] = (await db.query(`SELECT row_to_json(t)::text AS row FROM public.${table} t`)).rows.map(row => row.row);
    counts[table] = snapshot[table].length;
  }
  console.log(JSON.stringify({ project, mode: apply ? 'apply' : 'preview', users: users.length, before: counts, seedCategories: defaultCategories.length }));
  if (apply) {
    const backupDir = resolve('C:/PROJECTS/MM/private/database-backups', `${new Date().toISOString().replaceAll(':', '-')}-${randomUUID()}`);
    if (!backupDir.startsWith(resolve('C:/PROJECTS/MM/private/database-backups') + '\\') && process.platform === 'win32') throw new Error('INVALID_BACKUP_DIRECTORY');
    mkdirSync(backupDir, { recursive: true, mode: 0o700 });
    if (process.platform === 'win32') execFileSync('icacls', [backupDir, '/inheritance:r', '/grant:r', `${process.env.USERDOMAIN}\\${process.env.USERNAME}:(OI)(CI)F`], { stdio: 'pipe' });
    backupPath = resolve(backupDir, 'financial-data.json');
    const payload = JSON.stringify({ format: 'pisto-financial-snapshot-v1', project, keepUser, createdAt: new Date().toISOString(), counts, tables: snapshot });
    writeFileSync(backupPath, payload, { flag: 'wx', mode: 0o600 });
    const digest = createHash('sha256').update(payload).digest('hex');
    if (createHash('sha256').update(readFileSync(backupPath)).digest('hex') !== digest) throw new Error('BACKUP_VERIFICATION_FAILED');
    writeFileSync(resolve(backupDir, 'sha256.txt'), digest, { flag: 'wx', mode: 0o600 });
    await resetFinancialData(db, keepUser);
    const after = {};
    for (const table of snapshotTables) after[table] = (await db.query(`SELECT count(*)::int AS n FROM public.${table}`)).rows[0].n;
    const expected = Object.fromEntries(snapshotTables.map(table => [table, table === 'categories' ? defaultCategories.length : ['profiles', 'workspaces', 'workspace_members'].includes(table) ? 1 : 0]));
    if (JSON.stringify(after) !== JSON.stringify(expected)) throw new Error('UNEXPECTED_POST_RESET_COUNTS');
    await db.query('COMMIT');
    console.log(JSON.stringify({ cleaned: true, after, backupPath, schemaUnchanged: true, authUnchanged: true }));
  } else await db.query('ROLLBACK');
} catch (error) {
  await db.query('ROLLBACK').catch(() => {});
  console.error(JSON.stringify({ cleaned: false, code: error.code ?? error.message ?? 'FAILED', backupPath }));
  process.exitCode = 1;
} finally { await db.end(); }
