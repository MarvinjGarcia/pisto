import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { PGlite } from '@electric-sql/pglite';

test('financial schema enforces tenant isolation and atomic movements', async () => {
  const db = new PGlite();
  try {
    // Minimal Supabase identity contract, in disposable in-memory PostgreSQL.
    await db.exec(`
      CREATE ROLE anon;
      CREATE ROLE authenticated;
      CREATE SCHEMA auth;
      CREATE TABLE auth.users (id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
        $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;
      GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
    `);
    await db.exec(readFileSync(new URL('../supabase/migrations/20261009000100_financial_foundation.sql', import.meta.url), 'utf8'));
    const alice = '00000000-0000-0000-0000-000000000001';
    const bob = '00000000-0000-0000-0000-000000000002';
    await db.query('INSERT INTO auth.users VALUES ($1), ($2)', [alice, bob]);
    const members = await db.query('SELECT user_id, workspace_id FROM public.workspace_members');
    const wa = members.rows.find((r) => r.user_id === alice).workspace_id;
    const wb = members.rows.find((r) => r.user_id === bob).workspace_id;
    const aa = (await db.query("INSERT INTO public.accounts(workspace_id,name) VALUES ($1,'Cash') RETURNING id", [wa])).rows[0].id;
    const ab = (await db.query("INSERT INTO public.accounts(workspace_id,name) VALUES ($1,'Other user cash') RETURNING id", [wb])).rows[0].id;
    const destination = (await db.query("INSERT INTO public.accounts(workspace_id,name) VALUES ($1,'Bank') RETURNING id", [wa])).rows[0].id;
    const category = (await db.query("INSERT INTO public.categories(workspace_id,name,kind) VALUES ($1,'Food','expense') RETURNING id", [wa])).rows[0].id;

    const movement = async (kind, entries, cat = null) => {
      await db.exec('BEGIN');
      try {
        const r = await db.query(`INSERT INTO public.financial_transactions
          (workspace_id,kind,category_id,occurred_at,created_by,idempotency_key)
          VALUES ($1,$2,$3,now(),$4,gen_random_uuid()) RETURNING id`, [wa, kind, cat, alice]);
        for (const [account, amount] of entries) {
          await db.query(`INSERT INTO public.transaction_entries
            (workspace_id,transaction_id,account_id,currency,amount_minor)
            VALUES ($1,$2,$3,'HNL',$4)`, [wa, r.rows[0].id, account, amount]);
        }
        await db.exec('COMMIT');
      } catch (error) {
        await db.exec('ROLLBACK');
        throw error;
      }
    };

    await movement('income', [[aa, 10000]]);
    await movement('expense', [[aa, -1500]], category);
    await movement('transfer', [[aa, -2000], [destination, 2000]]);
    await assert.rejects(movement('expense', [[aa, 100]], category), (e) => e.code === '23514');
    await assert.rejects(movement('transfer', [[aa, -100]]), (e) => e.code === '23514');
    await assert.rejects(movement('transfer', [[aa, -100], [destination, 90]]), (e) => e.code === '23514');
    await assert.rejects(movement('income', [[ab, 100]]), (e) => e.code === '23503');
    await assert.rejects(movement('income', [[aa, 100]], category), (e) => e.code === '23503');
    assert.equal((await db.query('SELECT count(*)::int AS n FROM public.financial_transactions')).rows[0].n, 3);
    assert.equal(Number((await db.query('SELECT balance_minor FROM public.account_balances WHERE account_id=$1', [aa])).rows[0].balance_minor), 6500);

    await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [alice]);
    await db.exec('SET ROLE authenticated');
    for (const table of ['workspaces', 'workspace_members', 'accounts', 'categories', 'financial_transactions', 'transaction_entries', 'account_balances']) {
      const column = table === 'workspaces' ? 'id' : 'workspace_id';
      const rows = await db.query(`SELECT * FROM public.${table} WHERE ${column}=$1`, [wb]);
      assert.equal(rows.rows.length, 0, `Alice cannot read Bob's ${table}`);
    }
    assert.equal((await db.query('SELECT * FROM public.accounts')).rows.length, 2);
    assert.equal((await db.query('SELECT * FROM public.profiles')).rows.length, 1);
    await assert.rejects(db.query("INSERT INTO public.accounts(workspace_id,name) VALUES ($1,'Forbidden')", [wa]), (e) => e.code === '42501');
    await db.exec('RESET ROLE; SET ROLE anon');
    await assert.rejects(db.query('SELECT * FROM public.accounts'), (e) => e.code === '42501');
  } finally {
    await db.close();
  }
});
