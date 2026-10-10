import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';

test('categories enforce identity, write roles, valid presentation and immutable kind', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
      CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
        $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;
      GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    for (const file of ['20261009000100_financial_foundation.sql','20261009000200_account_operations.sql','20261009000300_category_operations.sql','20261010000100_category_icon_catalog.sql']) {
      await db.exec(readFileSync(new URL(`../supabase/migrations/${file}`,import.meta.url),'utf8'));
    }
    const alice=randomUUID(), bob=randomUUID();
    await db.query('INSERT INTO auth.users VALUES ($1),($2)',[alice,bob]);
    const members=(await db.query('SELECT user_id,workspace_id FROM public.workspace_members')).rows;
    const wa=members.find(row=>row.user_id===alice).workspace_id, wb=members.find(row=>row.user_id===bob).workspace_id;
    const asUser=async (user,action) => {
      await db.exec('BEGIN; SET LOCAL ROLE authenticated');
      try {
        await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[user]);
        const result=await action(); await db.exec('COMMIT'); return result;
      } catch(error) { await db.exec('ROLLBACK'); throw error; }
    };
    const create=(workspace,id,name,kind='expense',color='#18864b',icon='tag') => db.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[workspace,id,name,kind,color,icon]);
    const update=(workspace,id,name,color='#234567',icon='utensils') => db.query('SELECT private.update_category($1,$2,$3,$4,$5)',[workspace,id,name,color,icon]);
    const food=randomUUID(),salary=randomUUID();
    await asUser(alice,()=>create(wa,food,' Comida ','expense','#ABCDEF','utensils'));
    await asUser(alice,()=>create(wa,food,'Comida','expense','#abcdef','utensils'));
    await asUser(alice,()=>create(wa,salary,'Salario','income','#18864b','briefcase-business'));
    assert.equal((await db.query('SELECT count(*)::int AS n FROM public.categories')).rows[0].n,2);
    await assert.rejects(asUser(alice,()=>create(wa,food,'Different')),error=>error.code==='23505');
    await assert.rejects(asUser(bob,()=>create(wa,randomUUID(),'Forbidden')),error=>error.code==='42501');
    await assert.rejects(asUser(bob,()=>update(wb,food,'Cross workspace')),error=>error.code==='P0002');
    for (const args of [['Bad','transfer','#18864b','tag'],['   ','expense','#18864b','tag'],['Bad','expense','red','tag'],['Bad','expense','#18864b','<svg>']]) {
      await assert.rejects(asUser(alice,()=>create(wa,randomUUID(),...args)),error=>error.code==='22023');
    }
    await assert.rejects(asUser(alice,()=>update(wa,food,'Bad','#GGGGGG')),error=>error.code==='22023');
    // The catalog grew past the old ten icons: any plain identifier is stored, nothing else.
    for (const icon of ['coffee','gamepad-2','briefcase-business','building-2','a']) {
      const id=randomUUID();
      await asUser(alice,()=>create(wa,id,`Icono ${icon}`,'expense','#18864b',icon));
      await asUser(alice,()=>create(wa,id,`Icono ${icon}`,'expense','#18864b',icon));
      await asUser(alice,()=>update(wa,id,`Icono ${icon}`,'#234567','piggy-bank'));
      assert.equal((await db.query('SELECT icon FROM public.categories WHERE id=$1',[id])).rows[0].icon,'piggy-bank');
    }
    for (const icon of ['','Tag','TAG','tag_2','2fast','-tag','tag-','ta--g','tag ','tag/x','<svg>','http://x.example/i.svg','javascript:alert(1)','../tag','data:image/svg+xml;base64,AAAA','x'.repeat(41)]) {
      await assert.rejects(asUser(alice,()=>create(wa,randomUUID(),'Bad icon','expense','#18864b',icon)),error=>error.code==='22023',`create accepted ${JSON.stringify(icon)}`);
      await assert.rejects(asUser(alice,()=>update(wa,food,'Bad icon','#234567',icon)),error=>error.code==='22023',`update accepted ${JSON.stringify(icon)}`);
    }
    await assert.rejects(asUser(alice,()=>create(wa,randomUUID(),'Null icon','expense','#18864b',null)),error=>error.code==='22023');
    assert.equal((await db.query('SELECT icon FROM public.categories WHERE id=$1',[food])).rows[0].icon,'utensils');
    // Only authenticated users may call the operations; the replacement kept the privileges.
    await assert.rejects(db.query('SET ROLE anon').then(()=>db.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[wa,randomUUID(),'Anon','expense','#18864b','tag'])),error=>error.code==='42501'||error.code==='3F000');
    await db.exec('RESET ROLE');
    // Editing metadata must not affect existing categorized financial movements.
    const account=(await db.query("INSERT INTO public.accounts(workspace_id,name) VALUES ($1,'Cash') RETURNING id",[wa])).rows[0].id;
    const movement=randomUUID();
    await db.exec('BEGIN');
    await db.query(`INSERT INTO public.financial_transactions(id,workspace_id,kind,category_id,occurred_at,created_by,idempotency_key)
      VALUES($1,$2,'expense',$3,now(),$4,gen_random_uuid())`,[movement,wa,food,alice]);
    await db.query(`INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      VALUES($1,$2,$3,'HNL',-100)`,[wa,movement,account]);
    await db.exec('COMMIT');
    await asUser(alice,()=>update(wa,food,'Alimentación'));
    assert.deepEqual((await db.query('SELECT name,kind,color,icon FROM public.categories WHERE id=$1',[food])).rows[0],{name:'Alimentación',kind:'expense',color:'#234567',icon:'utensils'});
    assert.equal((await db.query('SELECT category_id FROM public.financial_transactions WHERE id=$1',[movement])).rows[0].category_id,food);
    await asUser(bob,async()=>{assert.equal((await db.query('SELECT * FROM public.categories WHERE workspace_id=$1',[wa])).rows.length,0)});
    await db.query("INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES($1,$2,'viewer')",[wa,bob]);
    // Comida, Salario y las cinco categorías creadas para probar iconos.
    await asUser(bob,async()=>{assert.equal((await db.query('SELECT * FROM public.categories WHERE workspace_id=$1',[wa])).rows.length,7)});
    await assert.rejects(asUser(bob,()=>create(wa,randomUUID(),'Viewer')),error=>error.code==='42501');
    await assert.rejects(asUser(bob,()=>update(wa,food,'Viewer')),error=>error.code==='42501');
    await assert.rejects(asUser(alice,()=>db.query("UPDATE public.categories SET kind='income' WHERE id=$1",[food])),error=>error.code==='42501');
    await assert.rejects(asUser(alice,()=>db.query("INSERT INTO public.categories(workspace_id,name,kind) VALUES($1,'Direct','expense')",[wa])),error=>error.code==='42501');
    await db.exec('SET ROLE anon');
    await assert.rejects(create(wa,randomUUID(),'Anonymous'),error=>error.code==='42501');
  } finally { await db.close(); }
});
