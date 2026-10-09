import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { createHash } from 'node:crypto';
import pg from 'pg';
import { extractDatabase, parseBackup } from '../apps/api/dist/imports/adapters/money-manager.js';

// Read-only reconciliation; never prints names, notes, amounts, emails or IDs.
const backupPath = process.argv[2];
if (!backupPath) throw new Error('Provide the local backup path');
const buffer = readFileSync(backupPath);
const hash = createHash('sha256').update(extractDatabase(buffer)).digest('hex');
const env = parseEnv(readFileSync(new URL('../apps/api/.env', import.meta.url), 'utf8'));
const target = new URL(env.DATABASE_URL);
if (target.hostname !== 'db.loasrjnvhsalzwcinucl.supabase.co' || target.pathname !== '/postgres' || !env.DATABASE_CA_CERT_PATH)
  throw new Error('Expected the personal project with verified TLS');
const client = new pg.Client({ connectionString: env.DATABASE_URL,
  ssl: { rejectUnauthorized: true, ca: readFileSync(env.DATABASE_CA_CERT_PATH, 'utf8') },
  connectionTimeoutMillis: 5000, query_timeout: 30000 });
try {
  await client.connect();
  await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
  const runs = (await client.query('SELECT id,workspace_id,user_id,date_offset FROM public.import_runs WHERE source_hash=$1 AND source=$2', [hash, 'money_manager'])).rows;
  if (runs.length !== 1) {
    console.log(JSON.stringify({ matchedImports: runs.length, audited: false, reason: runs.length ? 'AMBIGUOUS_IMPORT' : 'NO_MATCHING_IMPORT' }));
  } else {
    const run = runs[0];
    const plan = parseBackup(buffer, run.date_offset, run.user_id);
    const accounts = (await client.query('SELECT a.*,b.balance_minor::text FROM public.accounts a JOIN public.account_balances b ON b.account_id=a.id AND b.workspace_id=a.workspace_id WHERE a.workspace_id=$1', [run.workspace_id])).rows;
    const categories = (await client.query('SELECT * FROM public.categories WHERE workspace_id=$1', [run.workspace_id])).rows;
    const movements = (await client.query('SELECT * FROM public.financial_transactions WHERE workspace_id=$1', [run.workspace_id])).rows;
    const entries = (await client.query('SELECT transaction_id,account_id,currency,amount_minor::text FROM public.transaction_entries WHERE workspace_id=$1', [run.workspace_id])).rows;
    const references = (await client.query('SELECT entity_type,external_id,internal_id FROM public.import_references WHERE run_id=$1', [run.id])).rows;
    const owner = (await client.query("SELECT 1 FROM public.workspace_members WHERE workspace_id=$1 AND user_id=$2 AND role='owner'", [run.workspace_id, run.user_id])).rowCount === 1;
    const issues = { missingAccounts: 0, accountMetadata: 0, balanceDifferences: 0, missingCategories: 0, categoryMetadata: 0,
      missingMovements: 0, movementDifferences: 0, ledgerDifferences: 0, openingDifferences: 0, referenceDifferences: 0 };
    const expectedReferences = [];
    const ledger = id => entries.filter(e => e.transaction_id === id).map(e => `${e.account_id}:${e.currency}:${e.amount_minor}`).sort();
    const same = (a,b) => JSON.stringify(a) === JSON.stringify(b);
    for (const a of plan.accounts) {
      expectedReferences.push(`account:${a.externalId}:${a.id}`);
      const actual = accounts.find(item => item.id === a.id);
      if (!actual) { issues.missingAccounts++; continue; }
      if (actual.name !== a.name.trim() || actual.currency !== a.currency || actual.include_in_total !== a.includeInTotal || Boolean(actual.archived_at) !== a.archived) issues.accountMetadata++;
      if (actual.balance_minor !== a.expectedMinor) issues.balanceDifferences++;
      const opening = movements.find(item => item.id === a.id);
      if (BigInt(a.openingMinor) === 0n) { if (opening) issues.openingDifferences++; }
      else if (!opening || opening.kind !== 'opening_balance' || opening.deleted_at || !same(ledger(a.id), [`${a.id}:${a.currency}:${a.openingMinor}`])) issues.openingDifferences++;
    }
    for (const c of plan.categories) {
      expectedReferences.push(`category:${c.externalId}:${c.id}`);
      const actual = categories.find(item => item.id === c.id);
      if (!actual) issues.missingCategories++;
      else if (actual.name !== c.name.trim() || actual.kind !== c.kind || actual.color !== c.color || Boolean(actual.archived_at) !== c.archived) issues.categoryMetadata++;
    }
    for (const m of plan.movements) {
      expectedReferences.push(`movement:${m.externalId}:${m.id}`);
      const actual = movements.find(item => item.id === m.id);
      if (!actual) { issues.missingMovements++; continue; }
      if (actual.kind !== m.kind || actual.category_id !== m.categoryId || new Date(actual.occurred_at).getTime() !== Date.parse(m.occurredAt) || actual.note !== m.note || actual.deleted_at) issues.movementDifferences++;
      const currency = plan.accounts.find(a => a.id === m.accountId).currency;
      const expected = [`${m.accountId}:${currency}:${BigInt(m.amountMinor) * (m.kind === 'income' ? 1n : -1n)}`];
      if (m.destinationId) expected.push(`${m.destinationId}:${currency}:${m.amountMinor}`);
      if (!same(ledger(m.id), expected.sort())) issues.ledgerDifferences++;
    }
    const actualRefs = new Set(references.map(r => `${r.entity_type}:${r.external_id}:${r.internal_id}`));
    issues.referenceDifferences = expectedReferences.filter(r => !actualRefs.has(r)).length + [...actualRefs].filter(r => !expectedReferences.includes(r)).length;
    const importedIds = new Set([...plan.movements.map(m => m.id), ...plan.accounts.filter(a => BigInt(a.openingMinor) !== 0n).map(a => a.id)]);
    const additional = { accounts: accounts.filter(a => !plan.accounts.some(p => p.id === a.id)).length,
      categories: categories.filter(c => !plan.categories.some(p => p.id === c.id)).length,
      movements: movements.filter(m => !importedIds.has(m.id)).length };
    console.log(JSON.stringify({ audited: true, matchedImports: 1, ownerMembershipValid: owner, dateOffset: run.date_offset,
      expected: { accounts: plan.accounts.length, categories: plan.categories.length, movements: plan.movements.length, openingAdjustments: importedIds.size - plan.movements.length },
      actual: { accounts: accounts.length, categories: categories.length, movements: movements.filter(m => m.kind !== 'opening_balance').length, openingAdjustments: movements.filter(m => m.kind === 'opening_balance').length, references: references.length },
      additional, issues, exactMatch: owner && Object.values(issues).every(n => n === 0) && Object.values(additional).every(n => n === 0), wroteDatabase: false }));
  }
  await client.query('ROLLBACK');
} catch (error) {
  await client.query('ROLLBACK').catch(() => {});
  console.error(JSON.stringify({ audited: false, code: error.code ?? 'AUDIT_FAILED', wroteDatabase: false }));
  process.exitCode = 1;
} finally { await client.end(); }
