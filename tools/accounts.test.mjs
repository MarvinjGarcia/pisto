import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';

test('account operations are atomic, idempotent and enforce workspace write roles', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
      CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
        $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;
      GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    for (const file of ['20261009000100_financial_foundation.sql','20261009000200_account_operations.sql','20261017000100_account_styles.sql','20261111000100_account_wallet_design.sql','20261111000300_account_wallet_patterns.sql','20261113000100_account_card_details.sql']) {
      await db.exec(readFileSync(new URL(`../supabase/migrations/${file}`,import.meta.url),'utf8'));
    }
    const alice = randomUUID(), bob = randomUUID();
    await db.query('INSERT INTO auth.users VALUES ($1),($2)', [alice,bob]);
    const members = (await db.query('SELECT user_id,workspace_id FROM public.workspace_members')).rows;
    const wa = members.find(row => row.user_id === alice).workspace_id;
    const wb = members.find(row => row.user_id === bob).workspace_id;
    const asUser = async (user, operation) => {
      await db.exec('BEGIN; SET LOCAL ROLE authenticated');
      try {
        await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [user]);
        const result = await operation();
        await db.exec('COMMIT');
        return result;
      } catch (error) { await db.exec('ROLLBACK'); throw error; }
    };
    const create = (workspace,id,name,amount,currency='HNL') => db.query(
      'SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)', [workspace,id,name,'cash',currency,amount,true]);
    const aid = randomUUID();
    await asUser(alice, () => create(wa,aid,'Efectivo','12345'));
    await asUser(alice, () => create(wa,aid,'Efectivo','12345'));
    assert.equal((await db.query('SELECT count(*)::int AS n FROM public.accounts')).rows[0].n,1);
    assert.equal((await db.query('SELECT count(*)::int AS n FROM public.financial_transactions')).rows[0].n,1);
    assert.equal(String((await db.query('SELECT balance_minor FROM public.account_balances WHERE account_id=$1',[aid])).rows[0].balance_minor),'12345');
    const cooperative = randomUUID();
    await asUser(alice, () => db.query(
      'SELECT private.create_account($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [wa,cooperative,'Cooperativa principal','cooperative','HNL','0',true,'#2b7c86','users']));
    assert.deepEqual(
      (await db.query('SELECT kind,color,icon FROM public.accounts WHERE id=$1',[cooperative])).rows[0],
      {kind:'cooperative',color:'#2b7c86',icon:'users'});
    await assert.rejects(asUser(alice, () => create(wa,aid,'Different','12345')), error => error.code==='23505');
    await assert.rejects(asUser(bob, () => create(wa,randomUUID(),'Forbidden','500')), error => error.code==='42501');
    await assert.rejects(asUser(bob, () => db.query('SELECT private.update_account($1,$2,$3,$4,$5)',[wb,aid,'Hacked','bank',true])), error => error.code==='P0002');
    await assert.rejects(asUser(alice, () => create(wa,randomUUID(),'Invalid','9007199254740992')), error => error.code==='22023');
    await assert.rejects(asUser(alice, () => create(wa,randomUUID(),'Invalid currency','10','JPY')), error => error.code==='22023');
    await assert.rejects(asUser(alice, () => create(wa,randomUUID(),'   ','10')), error => error.code==='22023');
    await asUser(alice, () => db.query('SELECT private.update_account($1,$2,$3,$4,$5)',[wa,aid,'Banco','bank',false]));
    assert.equal((await db.query('SELECT name FROM public.accounts WHERE id=$1',[aid])).rows[0].name,'Banco');
    await asUser(alice, () => db.query('SELECT private.set_account_card_design($1,$2,$3)', [wa,aid,'rings']));
    assert.equal((await db.query('SELECT card_design FROM public.accounts WHERE id=$1',[aid])).rows[0].card_design,'rings');
    for (const design of ['waves', 'diagonal', 'dots']) {
      await asUser(alice, () => db.query('SELECT private.set_account_card_design($1,$2,$3)', [wa,aid,design]));
      assert.equal((await db.query('SELECT card_design FROM public.accounts WHERE id=$1',[aid])).rows[0].card_design,design);
      await assert.rejects(asUser(bob, () => db.query('SELECT private.set_account_card_design($1,$2,$3)', [wa,aid,design])), error => error.code==='42501');
    }
    for (const design of ['grid', 'topo', 'stripes', 'mesh', 'monogram']) {
      await asUser(alice, () => db.query('SELECT private.set_account_card_design($1,$2,$3)', [wa,aid,design]));
      assert.equal((await db.query('SELECT card_design FROM public.accounts WHERE id=$1',[aid])).rows[0].card_design,design);
    }
    await assert.rejects(asUser(alice, () => db.query('SELECT private.set_account_card_design($1,$2,$3)', [wa,aid,'invalid'])), error => error.code==='22023');
    await assert.rejects(asUser(bob, () => db.query('SELECT private.set_account_card_design($1,$2,$3)', [wa,aid,'plain'])), error => error.code==='42501');
    assert.equal(String((await db.query('SELECT balance_minor FROM public.account_balances WHERE account_id=$1',[aid])).rows[0].balance_minor),'12345');
    const zero = randomUUID(), negative = randomUUID();
    const designed = [wa,zero,'Empty','cash','HNL','0',true,null,null,'gradient'];
    const createDesigned = (args) => db.query('SELECT private.create_account_with_design($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',args);
    await asUser(alice, () => createDesigned(designed));
    await asUser(alice, () => createDesigned(designed));
    await assert.rejects(asUser(alice, () => createDesigned([...designed.slice(0,9),'rings'])), error => error.code==='23505');
    assert.equal((await db.query('SELECT card_design FROM public.accounts WHERE id=$1',[zero])).rows[0].card_design,'gradient');
    await asUser(alice, () => create(wa,negative,'Debt','-50000','USD'));
    assert.equal((await db.query('SELECT count(*)::int AS n FROM public.financial_transactions')).rows[0].n,2);
    assert.equal(String((await db.query('SELECT balance_minor FROM public.account_balances WHERE account_id=$1',[negative])).rows[0].balance_minor),'-50000');
    await db.query("INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES ($1,$2,'viewer')",[wa,bob]);
    await assert.rejects(asUser(bob, () => create(wa,randomUUID(),'Viewer cannot write','10')), error => error.code==='42501');
    await assert.rejects(asUser(bob, () => db.query('SELECT private.update_account($1,$2,$3,$4,$5)',[wa,aid,'Viewer edit','bank',true])), error => error.code==='42501');
    await assert.rejects(asUser(alice, () => db.query("INSERT INTO public.accounts(workspace_id,name) VALUES ($1,'Direct')",[wa])), error => error.code==='42501');
    await asUser(alice, async () => {
      assert.equal((await db.query('SELECT * FROM public.accounts WHERE workspace_id=$1',[wb])).rows.length,0);
    });
    // A collision in the movement ID must roll back the account insertion as well.
    const collision = randomUUID();
    await db.exec('BEGIN');
    await db.query(`INSERT INTO public.financial_transactions(id,workspace_id,kind,occurred_at,created_by,idempotency_key)
      VALUES ($1,$2,'opening_balance',now(),$3,gen_random_uuid())`,[collision,wa,alice]);
    await db.query(`INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      VALUES ($1,$2,$3,'HNL',999)`,[wa,collision,aid]);
    await db.exec('COMMIT');
    await assert.rejects(asUser(alice, () => create(wa,collision,'Must roll back','100')), error => error.code==='23505');
    assert.equal((await db.query('SELECT * FROM public.accounts WHERE id=$1',[collision])).rows.length,0);
    // Imported-sized data, deliberately without ANALYZE: the production failure
    // appeared immediately after importing into an otherwise empty database.
    await db.exec('BEGIN');
    await db.query(`WITH imported AS (
      INSERT INTO public.financial_transactions(workspace_id,kind,occurred_at,created_by,idempotency_key)
      SELECT $1,'opening_balance',now(),$2,gen_random_uuid() FROM generate_series(1,1324)
      RETURNING id
    ) INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      SELECT $1,id,$3,'HNL',1 FROM imported`,[wa,alice,aid]);
    await db.query('UPDATE public.financial_transactions SET deleted_at=now() WHERE id=$1',[collision]);
    await db.exec('COMMIT');
    const querySource = readFileSync(new URL('../apps/api/src/accounts/account-query.ts',import.meta.url),'utf8');
    const optimized = querySource.match(/`([\s\S]+)`;/)[1];
    const expected = (await db.query('SELECT account_id,balance_minor::text FROM public.account_balances WHERE workspace_id=$1',[wa])).rows;
    await asUser(alice,async () => {
      const actual = (await db.query(optimized,[wa])).rows;
      assert.equal(actual.length,4);
      for (const account of actual) assert.equal(account.balance_minor,expected.find(row => row.account_id===account.id).balance_minor);
      assert.equal(actual.find(row => row.id===zero).balance_minor,'0');
      assert.equal(actual.find(row => row.id===negative).balance_minor,'-50000');
      assert.equal((await db.query(optimized,[wb])).rows.length,0);
    });
    await asUser(bob,async () => {
      assert.equal((await db.query(optimized,[wa])).rows.length,4); // viewer read access
    });
    // Explicit rollback also restores user claims/role on a pooled connection.
    assert.equal((await db.query("SELECT current_setting('request.jwt.claim.sub',true) AS sub")).rows[0].sub,'');
    await db.exec('SET ROLE anon');
    await assert.rejects(create(wa,randomUUID(),'Anonymous','1'), error => error.code==='42501');
  } finally { await db.close(); }
});
