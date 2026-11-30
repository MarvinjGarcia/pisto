import { readFileSync, readdirSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
describe('workspace creation boundary', () => {
  it('creates an owner and optional defaults atomically, isolates users and retries without duplicating', async () => {
    const db = new PGlite();
    try {
      await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;CREATE TABLE auth.users(id uuid PRIMARY KEY);
        CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
        GRANT USAGE ON SCHEMA auth TO authenticated;GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
      const dir = new URL('../../../../supabase/migrations/', import.meta.url);
      for (const file of readdirSync(dir)
        .filter((f) => f.endsWith('.sql'))
        .sort())
        await db.exec(readFileSync(new URL(file, dir), 'utf8'));
      const alice = randomUUID(),
        bob = randomUUID(),
        operation = randomUUID();
      await db.query('INSERT INTO auth.users VALUES($1),($2)', [alice, bob]);
      async function run(user: string | null, args: unknown[]) {
        await db.exec('BEGIN;SET LOCAL ROLE authenticated');
        try {
          await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [
            user ?? '',
          ]);
          const result = await db.query<{ id: string }>(
            'SELECT private.create_workspace($1,$2,$3,$4) id',
            args,
          );
          await db.exec('COMMIT');
          return result.rows[0]!.id;
        } catch (error) {
          await db.exec('ROLLBACK');
          throw error;
        }
      }
      const args = [operation, ' Travel ', 'HNL', true],
        id = await run(alice, args);
      expect(await run(alice, args)).toBe(id);
      expect(
        (await db.query('SELECT name FROM public.workspaces WHERE id=$1', [id]))
          .rows[0],
      ).toEqual({ name: 'Travel' });
      expect(
        (
          await db.query(
            'SELECT user_id,role FROM public.workspace_members WHERE workspace_id=$1',
            [id],
          )
        ).rows,
      ).toEqual([{ user_id: alice, role: 'owner' }]);
      const categories = (
        await db.query(
          'SELECT name,kind,color,icon FROM public.categories WHERE workspace_id=$1 ORDER BY name',
          [id],
        )
      ).rows;
      const seeds = JSON.parse(
        readFileSync(
          new URL(
            '../../../../supabase/seeds/default-categories.json',
            import.meta.url,
          ),
          'utf8',
        ),
      ) as { name: string }[];
      expect(categories).toEqual(
        seeds.sort((a, b) => a.name.localeCompare(b.name, 'es')),
      );
      expect(
        (
          await db.query(
            'SELECT * FROM public.accounts WHERE workspace_id=$1',
            [id],
          )
        ).rows,
      ).toHaveLength(0);
      expect(
        (
          await db.query(
            'SELECT * FROM public.financial_transactions WHERE workspace_id=$1',
            [id],
          )
        ).rows,
      ).toHaveLength(0);
      await expect(
        run(alice, [operation, 'Different', 'USD', true]),
      ).rejects.toMatchObject({ code: '23505' });
      expect(await run(bob, args)).not.toBe(id);
      const blank = await run(alice, [randomUUID(), 'Empty', 'USD', false]);
      expect(
        (
          await db.query(
            'SELECT * FROM public.categories WHERE workspace_id=$1',
            [blank],
          )
        ).rows,
      ).toHaveLength(0);
      const before = (await db.query('SELECT id FROM public.workspaces')).rows
        .length;
      for (const bad of [
        [randomUUID(), '', 'HNL', true],
        [randomUUID(), 'Bad', 'XXX', true],
        [randomUUID(), 'Bad', 'HNL', null],
      ])
        await expect(run(alice, bad)).rejects.toMatchObject({ code: '22023' });
      await expect(run(null, args)).rejects.toMatchObject({ code: '42501' });
      expect(
        (await db.query('SELECT id FROM public.workspaces')).rows,
      ).toHaveLength(before);
      await db.exec('BEGIN;SET LOCAL ROLE authenticated');
      await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [
        bob,
      ]);
      expect(
        (await db.query('SELECT id FROM public.workspaces WHERE id=$1', [id]))
          .rows,
      ).toHaveLength(0);
      await expect(
        db.query('SELECT * FROM private.workspace_creations'),
      ).rejects.toMatchObject({ code: '42501' });
      await db.exec('ROLLBACK');
    } finally {
      await db.close();
    }
    // Base PGlite con todas las migraciones: en CI ronda los 5 s por omisión.
  }, 30000);
});
