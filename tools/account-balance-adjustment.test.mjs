import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';

test('balance adjustment records one signed movement and rejects stale balances', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
      CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
        $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;
      GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    for (const file of [
      '20261009000100_financial_foundation.sql',
      '20261009000200_account_operations.sql',
      '20261009000400_transaction_operations.sql',
      '20261017000100_account_styles.sql',
      '20261108000100_account_balance_adjustment.sql',
    ]) await db.exec(readFileSync(new URL(`../supabase/migrations/${file}`, import.meta.url), 'utf8'));
    const user = randomUUID();
    await db.query('INSERT INTO auth.users VALUES ($1)', [user]);
    const workspace = (await db.query('SELECT workspace_id FROM public.workspace_members WHERE user_id=$1', [user])).rows[0].workspace_id;
    const account = randomUUID();
    const asUser = async (operation) => {
      await db.exec('BEGIN; SET LOCAL ROLE authenticated');
      try {
        await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [user]);
        const result = await operation();
        await db.exec('COMMIT');
        return result;
      } catch (error) { await db.exec('ROLLBACK'); throw error; }
    };
    await asUser(() => db.query(
      'SELECT private.create_account($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [workspace, account, 'Efectivo', 'cash', 'HNL', '10000', true, '#1d7a50', 'banknote'],
    ));
    const adjust = (target, expected, operation) => asUser(() => db.query(
      'SELECT private.update_account_with_balance($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',
      [workspace, account, 'Efectivo', 'cash', true, '#1d7a50', 'banknote', target, expected, operation],
    ));
    const expense = randomUUID();
    await adjust('7500', '10000', expense);
    await adjust('7500', '10000', expense);
    assert.equal(String((await db.query('SELECT balance_minor FROM public.account_balances WHERE account_id=$1', [account])).rows[0].balance_minor), '7500');
    assert.deepEqual((await db.query('SELECT kind,note FROM public.financial_transactions WHERE id=$1', [expense])).rows[0], { kind: 'expense', note: 'Ajuste de saldo' });
    assert.equal((await db.query('SELECT count(*)::int AS count FROM public.financial_transactions WHERE workspace_id=$1', [workspace])).rows[0].count, 2);
    await assert.rejects(adjust('8000', '10000', randomUUID()), (error) => error.code === 'P0003');
    const income = randomUUID();
    await adjust('12000', '7500', income);
    assert.equal((await db.query('SELECT kind FROM public.financial_transactions WHERE id=$1', [income])).rows[0].kind, 'income');
    assert.equal(String((await db.query('SELECT balance_minor FROM public.account_balances WHERE account_id=$1', [account])).rows[0].balance_minor), '12000');
  } finally {
    await db.close();
  }
});
