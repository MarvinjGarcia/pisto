import { readFileSync, readdirSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { randomUUID, createHash } from 'node:crypto';
import pg from 'pg';

// This project's database only. Does not depend on or change the Supabase CLI login.
const env = parseEnv(readFileSync(new URL('../apps/api/.env',import.meta.url),'utf8'));
const target = new URL(env.DATABASE_URL);
const project = 'loasrjnvhsalzwcinucl';
const direct = target.hostname === `db.${project}.supabase.co` && target.username === 'postgres';
const pooler = target.hostname.endsWith('.pooler.supabase.com') && target.username === `postgres.${project}`;
if ((!direct && !pooler) || target.pathname !== '/postgres') {
  throw new Error('Expected the Money Manager personal database');
}
if (!env.DATABASE_CA_CERT_PATH) throw new Error('Database CA certificate is required');
const apply = process.argv.includes('--apply');
const migrationsDir = new URL('../supabase/migrations/',import.meta.url);
const files = readdirSync(migrationsDir).filter(file => /^\d{14}_[a-z_]+\.sql$/.test(file)).sort();
const client = new pg.Client({ connectionString: env.DATABASE_URL,
  ssl: { rejectUnauthorized: true, ca: readFileSync(env.DATABASE_CA_CERT_PATH,'utf8') },
  connectionTimeoutMillis: 5000, query_timeout: 30000 });
try {
  await client.connect();
  await client.query('BEGIN');
  await client.query("SET LOCAL lock_timeout='5s'");
  await client.query('SELECT pg_advisory_xact_lock(20261009)');
  const history = (await client.query('SELECT version FROM supabase_migrations.schema_migrations ORDER BY version')).rows.map(row => row.version);
  if (history.some(version => !files.some(file => file.startsWith(`${version}_`)))) throw new Error('UNKNOWN_REMOTE_MIGRATION');
  const pending = [];
  for (const file of files) {
    const version = file.slice(0,14), name = file.slice(15,-4);
    if (history.includes(version)) continue;
    if (history.some(applied => applied > version)) throw new Error('OUT_OF_ORDER_MIGRATION');
    const sql = readFileSync(new URL(file,migrationsDir),'utf8');
    await client.query(sql);
    await client.query('INSERT INTO supabase_migrations.schema_migrations(version,statements,name) VALUES ($1,$2,$3)',[version,[sql],name]);
    pending.push(file);
  }
  // Probe with an existing owner's identity. Everything under this savepoint is
  // rolled back, including the test account: no user financial data is retained.
  if (pending.includes('20261009000200_account_operations.sql')) {
    const owner = (await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if (owner) {
      await client.query('SAVEPOINT account_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const id = randomUUID();
      const args = [owner.workspace_id,id,'Migration probe','cash','HNL','12345',true];
      await client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)',args);
      await client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)',args);
      await client.query('SELECT private.update_account($1,$2,$3,$4,$5)',[owner.workspace_id,id,'Migration probe renamed','bank',false]);
      await client.query('SET CONSTRAINTS ALL IMMEDIATE');
      const balance = (await client.query('SELECT balance_minor::text FROM public.account_balances WHERE account_id=$1',[id])).rows[0];
      if (balance?.balance_minor !== '12345') throw new Error('ACCOUNT_PROBE_FAILED');
      await client.query('ROLLBACK TO SAVEPOINT account_probe');
    }
  }
  // Fondos nuevos: se prueban sobre una cuenta temporal que se deshace con el
  // savepoint.
  if (pending.includes('20261113000100_account_card_details.sql')) {
    const owner = (await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if (owner) {
      await client.query('SAVEPOINT card_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const id = randomUUID();
      await client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)',[owner.workspace_id,id,'Migration card probe','cash','HNL','0',true]);
      await client.query('SELECT private.set_account_card_design($1,$2,$3)',[owner.workspace_id,id,'topo']);
      const card = (await client.query('SELECT card_design FROM public.accounts WHERE id=$1',[id])).rows[0];
      if (card?.card_design !== 'topo') throw new Error('CARD_PROBE_FAILED');
      await client.query('ROLLBACK TO SAVEPOINT card_probe');
    }
  }
  if (pending.includes('20261009000300_category_operations.sql')) {
    const owner = (await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if (owner) {
      await client.query('SAVEPOINT category_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const id=randomUUID();
      const args=[owner.workspace_id,id,'Migration category probe','expense','#18864b','tag'];
      await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',args);
      await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',args);
      await client.query('SELECT private.update_category($1,$2,$3,$4,$5)',[owner.workspace_id,id,'Migration category probe renamed','#234567','utensils']);
      const category=(await client.query('SELECT name,kind,color,icon FROM public.categories WHERE id=$1',[id])).rows[0];
      if (category?.name !== 'Migration category probe renamed' || category.kind !== 'expense' || category.icon !== 'utensils' || category.color !== '#234567') throw new Error('CATEGORY_PROBE_FAILED');
      await client.query('ROLLBACK TO SAVEPOINT category_probe');
    }
  }
  if (pending.includes('20261010000100_category_icon_catalog.sql')) {
    const owner = (await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if (owner) {
      await client.query('SAVEPOINT icon_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const id=randomUUID();
      await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[owner.workspace_id,id,'Migration icon probe','expense','#18864b','coffee']);
      await client.query('SELECT private.update_category($1,$2,$3,$4,$5)',[owner.workspace_id,id,'Migration icon probe','#18864b','gamepad-2']);
      if ((await client.query('SELECT icon FROM public.categories WHERE id=$1',[id])).rows[0]?.icon !== 'gamepad-2') throw new Error('ICON_PROBE_FAILED');
      // Markup and URLs must still be refused.
      await client.query('SAVEPOINT icon_probe_bad');
      let refused = false;
      try { await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[owner.workspace_id,randomUUID(),'Migration icon probe','expense','#18864b','<svg>']); }
      catch (error) { refused = error.code === '22023'; }
      await client.query('ROLLBACK TO SAVEPOINT icon_probe_bad');
      if (!refused) throw new Error('ICON_PROBE_ACCEPTED_MARKUP');
      await client.query('ROLLBACK TO SAVEPOINT icon_probe');
    }
  }
  if (pending.includes('20261009000400_transaction_operations.sql')) {
    const owner=(await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if(owner){
      await client.query('SAVEPOINT movement_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const cash=randomUUID(),bank=randomUUID(),food=randomUUID(),salary=randomUUID(),income=randomUUID(),expense=randomUUID(),transfer=randomUUID();
      for(const [id,name] of [[cash,'Probe cash'],[bank,'Probe bank']])await client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)',[owner.workspace_id,id,name,'cash','HNL','0',true]);
      for(const [id,name,kind] of [[food,'Probe food','expense'],[salary,'Probe salary','income']])await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[owner.workspace_id,id,name,kind,'#18864b','tag']);
      const save=async(id,kind,category,destination,amount,update=false)=>client.query('SELECT private.save_transaction($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',[owner.workspace_id,id,kind,cash,category,destination,amount,'2026-10-09T12:00:00Z','Movement probe',update]);
      await save(income,'income',salary,null,'10000');await save(income,'income',salary,null,'10000');
      await save(expense,'expense',food,null,'1500');await save(transfer,'transfer',null,bank,'2000');
      await save(expense,'expense',food,null,'1000',true);
      await client.query('SELECT private.cancel_transaction($1,$2)',[owner.workspace_id,transfer]);
      await client.query('SET CONSTRAINTS ALL IMMEDIATE');
      const balances=await client.query('SELECT account_id,balance_minor::text FROM public.account_balances WHERE account_id=ANY($1::uuid[])',[[cash,bank]]);
      if(balances.rows.find(row=>row.account_id===cash)?.balance_minor!=='9000'||balances.rows.find(row=>row.account_id===bank)?.balance_minor!=='0')throw new Error('MOVEMENT_BALANCE_PROBE_FAILED');
      const audit=await client.query('SELECT count(*)::int AS n FROM public.transaction_revisions WHERE transaction_id=ANY($1::uuid[])',[[expense,transfer]]);
      if(audit.rows[0].n!==2)throw new Error('MOVEMENT_AUDIT_PROBE_FAILED');
      await client.query('ROLLBACK TO SAVEPOINT movement_probe');
    }
  }
  if (pending.includes('20261010000200_transaction_restore.sql')) {
    const owner=(await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if(owner){
      await client.query('SAVEPOINT restore_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const cash=randomUUID(),food=randomUUID(),expense=randomUUID();
      await client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)',[owner.workspace_id,cash,'Restore probe','cash','HNL','10000',true]);
      await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[owner.workspace_id,food,'Restore probe','expense','#18864b','tag']);
      await client.query('SELECT private.save_transaction($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',[owner.workspace_id,expense,'expense',cash,food,null,'1500','2026-10-09T12:00:00Z','Restore probe',false]);
      const balance=async()=>(await client.query('SELECT balance_minor::text FROM public.account_balances WHERE account_id=$1',[cash])).rows[0]?.balance_minor;
      await client.query('SELECT private.cancel_transaction($1,$2)',[owner.workspace_id,expense]);
      if(await balance()!=='10000')throw new Error('RESTORE_PROBE_CANCEL_FAILED');
      for(let i=0;i<2;i++)await client.query('SELECT private.restore_transaction($1,$2)',[owner.workspace_id,expense]);
      await client.query('SET CONSTRAINTS ALL IMMEDIATE');
      if(await balance()!=='8500')throw new Error('RESTORE_PROBE_BALANCE_FAILED');
      const actions=(await client.query('SELECT action FROM public.transaction_revisions WHERE transaction_id=$1 ORDER BY action',[expense])).rows.map(row=>row.action).join();
      if(actions!=='cancel,restore')throw new Error('RESTORE_PROBE_AUDIT_FAILED');
      await client.query('ROLLBACK TO SAVEPOINT restore_probe');
    }
  }
  if (pending.includes('20261009000500_archive_operations.sql')) {
    const owner=(await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if(owner) {
      await client.query('SAVEPOINT archive_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const account=randomUUID(),category=randomUUID();
      await client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)',[owner.workspace_id,account,'Archive probe','cash','HNL','12345',true]);
      await client.query('SELECT private.create_category($1,$2,$3,$4,$5,$6)',[owner.workspace_id,category,'Archive probe','expense','#18864b','tag']);
      for(const archived of [true,true,false]) {
        await client.query('SELECT private.set_account_archived($1,$2,$3)',[owner.workspace_id,account,archived]);
        await client.query('SELECT private.set_category_archived($1,$2,$3)',[owner.workspace_id,category,archived]);
        const row=(await client.query('SELECT a.archived_at,b.balance_minor::text FROM public.accounts a JOIN public.account_balances b ON b.account_id=a.id WHERE a.id=$1',[account])).rows[0];
        if(!!row.archived_at!==archived||row.balance_minor!=='12345')throw new Error('ARCHIVE_PROBE_FAILED');
      }
      await client.query('SET CONSTRAINTS ALL IMMEDIATE');
      await client.query('ROLLBACK TO SAVEPOINT archive_probe');
    }
  }
  if (pending.includes('20261009000600_backup_import.sql')) {
    const owner=(await client.query("SELECT user_id,workspace_id FROM public.workspace_members WHERE role='owner' ORDER BY created_at LIMIT 1")).rows[0];
    if(owner) {
      await client.query('SAVEPOINT import_probe');
      await client.query('SET LOCAL ROLE authenticated');
      await client.query("SELECT set_config('request.jwt.claim.sub',$1,true)",[owner.user_id]);
      const workspace=randomUUID(),cash=randomUUID(),bank=randomUUID(),food=randomUUID(),expense=randomUUID(),transfer=randomUUID(),hash=createHash('sha256').update(randomUUID()).digest('hex');
      const accounts=[{id:cash,externalId:'cash',name:'Synthetic cash',currency:'HNL',includeInTotal:true,openingMinor:'10000',expectedMinor:'7000',archived:false},{id:bank,externalId:'bank',name:'Synthetic bank',currency:'HNL',includeInTotal:true,openingMinor:'0',expectedMinor:'2000',archived:true}];
      const categories=[{id:food,externalId:'food',name:'Synthetic food',kind:'expense',color:'#6366f1',archived:true}];
      const movements=[{id:expense,externalId:'expense',kind:'expense',accountId:cash,categoryId:food,destinationId:null,amountMinor:'1000',occurredAt:'2026-10-04T18:00:00Z',note:'Synthetic'},{id:transfer,externalId:'transfer',kind:'transfer',accountId:cash,categoryId:null,destinationId:bank,amountMinor:'2000',occurredAt:'2026-10-04T18:00:00Z',note:'Synthetic'}];
      const args=[owner.workspace_id,workspace,'Import probe',hash,'-06:00',JSON.stringify(accounts),JSON.stringify(categories),JSON.stringify(movements)];
      for(let i=0;i<2;i++) {
        const result=await client.query('SELECT private.import_money_manager($1,$2,$3,$4,$5,$6::jsonb,$7::jsonb,$8::jsonb) AS id',args);
        if(result.rows[0].id!==workspace)throw new Error('IMPORT_PROBE_FAILED');
      }
      await client.query('SET CONSTRAINTS ALL IMMEDIATE');
      const references=await client.query('SELECT count(*)::int AS n FROM public.import_references WHERE run_id IN (SELECT id FROM public.import_runs WHERE workspace_id=$1)',[workspace]);
      if(references.rows[0].n!==5)throw new Error('IMPORT_REFERENCES_PROBE_FAILED');
      await client.query('ROLLBACK TO SAVEPOINT import_probe');
    }
  }
  await client.query(apply ? 'COMMIT' : 'ROLLBACK');
  console.log(JSON.stringify({ status: apply ? 'applied' : 'validated_and_rolled_back', migrations: pending }));
} catch (error) {
  await client.query('ROLLBACK').catch(() => {});
  console.error(JSON.stringify({ status: 'failed', code: error.code ?? 'MIGRATION_FAILED' }));
  process.exitCode=1;
} finally { await client.end(); }
