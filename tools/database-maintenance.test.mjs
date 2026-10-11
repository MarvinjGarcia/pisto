import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
import { resetFinancialData, defaultCategories, seedCategories } from './database-maintenance.mjs';

test('reset preserves auth/profile/schema, seeds once, and import remains usable', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
      CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated; GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    const migrations = new URL('../supabase/migrations/', import.meta.url);
    for (const file of readdirSync(migrations).filter(file => file.endsWith('.sql')).sort()) await db.exec(readFileSync(new URL(file, migrations), 'utf8'));
    const user = randomUUID();
    await db.query('INSERT INTO auth.users VALUES($1)', [user]);
    await db.query("UPDATE public.profiles SET display_name='Synthetic user' WHERE id=$1", [user]);
    const original = (await db.query('SELECT workspace_id FROM public.workspace_members')).rows[0].workspace_id;
    const account = (await db.query("INSERT INTO public.accounts(workspace_id,name) VALUES($1,'Synthetic account') RETURNING id", [original])).rows[0].id;
    const run = (await db.query("INSERT INTO public.import_runs(workspace_id,user_id,source_hash,date_offset) VALUES($1,$2,$3,'-06:00') RETURNING id", [original, user, 'a'.repeat(64)])).rows[0].id;
    await db.query("INSERT INTO public.import_references VALUES($1,'account','synthetic',$2)", [run, account]);
    await db.exec('BEGIN');
    const movement = (await db.query("INSERT INTO public.financial_transactions(workspace_id,kind,occurred_at,created_by,idempotency_key) VALUES($1,'income',now(),$2,gen_random_uuid()) RETURNING id", [original, user])).rows[0].id;
    await db.query("INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor) VALUES($1,$2,$3,'HNL',100)", [original, movement, account]);
    await db.exec('COMMIT');
    await db.exec('BEGIN');
    const workspace = await resetFinancialData(db, user);
    await db.exec('COMMIT');
    assert.equal((await db.query('SELECT id FROM auth.users')).rows[0].id, user);
    assert.equal((await db.query('SELECT display_name FROM public.profiles')).rows[0].display_name, 'Synthetic user');
    assert.equal((await db.query('SELECT count(*)::int n FROM public.accounts')).rows[0].n, 0);
    assert.equal((await db.query('SELECT count(*)::int n FROM public.import_runs')).rows[0].n, 0);
    await seedCategories(db, workspace);
    assert.equal((await db.query('SELECT count(*)::int n FROM public.categories')).rows[0].n, defaultCategories.length);
    const imported = randomUUID();
    await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)", [user]);
    await db.exec('BEGIN; SET LOCAL ROLE authenticated');
    const importedAccounts = [{ id: randomUUID(), externalId: 'synthetic', name: 'Synthetic import', currency: 'HNL', openingMinor: '0', expectedMinor: '0', includeInTotal: true, archived: false }];
    await db.query("SELECT private.import_money_manager($1,$2,'Imported synthetic',$3,'-06:00',$4::jsonb,'[]'::jsonb,'[]'::jsonb)", [workspace, imported, 'a'.repeat(64), JSON.stringify(importedAccounts)]);
    await db.exec('COMMIT');
    assert.equal((await db.query('SELECT count(*)::int n FROM public.import_runs')).rows[0].n, 1);
    await db.query('INSERT INTO auth.users VALUES($1)', [randomUUID()]);
    await assert.rejects(resetFinancialData(db, user), /EXPECTED_SINGLE_CONFIRMED_USER/);
  } finally { await db.close(); }
});
