import { readFileSync } from 'node:fs';

export const dataTables = [
  'import_references', 'import_runs', 'transaction_revisions',
  'transaction_entries', 'financial_transactions', 'accounts', 'categories',
  'workspace_members', 'workspaces',
];
export const snapshotTables = [...dataTables, 'profiles'];
export const defaultCategories = JSON.parse(readFileSync(new URL('../supabase/seeds/default-categories.json', import.meta.url), 'utf8'));

export async function seedCategories(db, workspace) {
  // Explicit workspace, append-only, never overwrite renamed/archived records.
  return db.query(`INSERT INTO public.categories(workspace_id,name,kind,color,icon)
    SELECT $1,c.name,c.kind,c.color,c.icon
    FROM jsonb_to_recordset($2::jsonb) AS c(name text,kind text,color text,icon text)
    WHERE NOT EXISTS (SELECT 1 FROM public.categories old
      WHERE old.workspace_id=$1 AND old.kind=c.kind AND old.name=c.name)`,
    [workspace, JSON.stringify(defaultCategories)]);
}

export async function resetFinancialData(db, keepUser) {
  const users = (await db.query('SELECT id FROM auth.users')).rows;
  if (users.length !== 1 || users[0].id !== keepUser) throw new Error('EXPECTED_SINGLE_CONFIRMED_USER');
  const profiles = (await db.query('SELECT id FROM public.profiles WHERE id=$1', [keepUser])).rows;
  if (profiles.length !== 1) throw new Error('KEEP_USER_PROFILE_MISSING');
  // Caller must own a transaction and have saved a verified snapshot first.
  // Child-first deletion preserves FK checks; no CASCADE, TRUNCATE or DDL.
  for (const table of dataTables) await db.query(`DELETE FROM public.${table}`);
  const workspace = (await db.query("INSERT INTO public.workspaces(name,base_currency) VALUES('Personal','HNL') RETURNING id")).rows[0].id;
  await db.query("INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES($1,$2,'owner')", [workspace, keepUser]);
  await seedCategories(db, workspace);
  return workspace;
}
