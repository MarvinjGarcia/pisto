import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { PGlite } from '@electric-sql/pglite';

test('OAuth database sessions cannot update profile or workspace settings', async () => {
  const db = new PGlite();
  try {
    await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
      CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;
      GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    for (const file of [
      '20261009000100_financial_foundation.sql',
      '20261009000700_workspace_settings.sql',
      '20261108000200_mcp_oauth_read_only.sql',
    ]) {
      await db.exec(readFileSync(new URL(`../supabase/migrations/${file}`, import.meta.url), 'utf8'));
    }
    const user = '00000000-0000-0000-0000-000000000001';
    await db.query('INSERT INTO auth.users VALUES($1)', [user]);
    const workspace = (await db.query('SELECT workspace_id FROM public.workspace_members WHERE user_id=$1', [user])).rows[0].workspace_id;
    await db.query("SELECT set_config('request.jwt.claim.sub',$1,false)", [user]);
    await db.exec('SET ROLE authenticated');
    assert.equal((await db.query("UPDATE public.profiles SET display_name='Owner' WHERE id=$1", [user])).rowCount, 1);
    await db.query("SELECT set_config('request.jwt.claims',$1,false)", [JSON.stringify({ sub: user, client_id: 'chatgpt' })]);
    assert.equal((await db.query("UPDATE public.profiles SET display_name='Other' WHERE id=$1", [user])).rowCount, 0);
    assert.equal((await db.query("UPDATE public.workspaces SET name='Other' WHERE id=$1", [workspace])).rowCount, 0);
    assert.equal((await db.query('SELECT display_name FROM public.profiles WHERE id=$1', [user])).rows[0].display_name, 'Owner');
  } finally {
    await db.close();
  }
});
