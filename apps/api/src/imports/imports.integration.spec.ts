import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
import type { PoolClient } from 'pg';
import type { DatabaseService } from '../database/database.service.js';
import { ImportsService } from './imports.service.js';
import { parseBackup, extractDatabase } from './adapters/money-manager.js';
import { syntheticBackup } from './fixture.js';
describe('Money Manager import boundary', () => {
  it('parses a synthetic backup, reconciles balances and scopes identities by user', () => {
    const buffer = syntheticBackup(),
      plan = parseBackup(buffer, '-06:00', 'alice');
    expect(plan.accounts.map((a) => a.openingMinor)).toEqual(['10000', '0']);
    expect(plan.movements).toHaveLength(2);
    expect(plan.movements[0]?.occurredAt).toBe('2026-10-04T18:00:00.000Z');
    expect(plan.accounts[1]?.archived).toBe(true);
    expect(plan.categories[0]?.archived).toBe(true);
    const other = parseBackup(buffer, '-06:00', 'bob');
    expect(other.hash).toBe(plan.hash);
    expect(other.accounts[0]?.id).not.toBe(plan.accounts[0]?.id);
    expect(parseBackup(buffer, '-06:00', 'alice')).toEqual(plan);
    expect(() => extractDatabase(Buffer.from('not a backup'))).toThrow();
    const damaged = Buffer.from(buffer);
    damaged[45] ^= 1;
    expect(() => extractDatabase(damaged)).toThrow();
  });
  it('rejects incompatible dates, references, amounts and cross-currency transfers', () => {
    for (const sql of [
      'UPDATE "transaction" SET date=\'2026-02-30\'',
      'UPDATE "transaction" SET amountInAccountCurrency=-1',
      "DELETE FROM sync_link WHERE otherType='Account'",
      "UPDATE account SET currencyCode='USD' WHERE uid='bank'",
      "UPDATE transfer SET toAmount=1999,toCurrencyCode='HNL'",
    ]) {
      expect(() =>
        parseBackup(
          syntheticBackup((db) => db.exec(sql)),
          '-06:00',
        ),
      ).toThrow();
    }
    const uncategorized = parseBackup(
      syntheticBackup((db) =>
        db.exec("DELETE FROM sync_link WHERE otherType='Category'"),
      ),
      '-06:00',
    );
    expect(
      uncategorized.categories.some((c) => c.name === 'Gastos sin categoría'),
    ).toBe(true);
  });
  it('imports atomically, preserves archived history, retries safely and denies unauthorized users', async () => {
    const db = new PGlite();
    try {
      await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;CREATE TABLE auth.users(id uuid PRIMARY KEY);
        CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
        GRANT USAGE ON SCHEMA auth TO authenticated;GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
      for (const file of [
        '20261009000100_financial_foundation.sql',
        '20261009000200_account_operations.sql',
        '20261009000300_category_operations.sql',
        '20261009000400_transaction_operations.sql',
        '20261009000500_archive_operations.sql',
        '20261009000600_backup_import.sql',
      ])
        await db.exec(
          readFileSync(
            new URL(`../../../../supabase/migrations/${file}`, import.meta.url),
            'utf8',
          ),
        );
      const alice = randomUUID(),
        bob = randomUUID();
      await db.query('INSERT INTO auth.users VALUES($1),($2)', [alice, bob]);
      const context = (
        await db.query<{ workspace_id: string }>(
          'SELECT workspace_id FROM public.workspace_members WHERE user_id=$1',
          [alice],
        )
      ).rows[0]!.workspace_id;
      const withUser = async <T>(
        user: string,
        operation: (client: PoolClient) => Promise<T>,
      ) => {
        await db.exec('BEGIN; SET LOCAL ROLE authenticated');
        try {
          await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [
            user,
          ]);
          const result = await operation({
            query: (sql: string, args: unknown[]) => db.query(sql, args),
          } as unknown as PoolClient);
          await db.exec('COMMIT');
          return result;
        } catch (error) {
          await db.exec('ROLLBACK');
          throw error;
        }
      };
      const service = new ImportsService({
          withUser,
        } as unknown as DatabaseService),
        buffer = syntheticBackup();
      try {
        const preview = await service.preview(alice, context, {
          backupBase64: buffer.toString('base64'),
          dateOffset: '-06:00',
        });
        expect(
          (await db.query('SELECT * FROM public.import_runs')).rows,
        ).toHaveLength(0);
        expect(preview.accounts).toHaveLength(2);
        await expect(
          service.confirm(bob, context, {
            previewId: preview.previewId,
            name: 'Test import',
            confirm: true,
          }),
        ).rejects.toMatchObject({ status: 400 });
        await expect(
          service.confirm(alice, context, {
            previewId: preview.previewId,
            name: 'Test import',
            confirm: false,
          }),
        ).rejects.toMatchObject({ status: 400 });
        const result = await service.confirm(alice, context, {
          previewId: preview.previewId,
          name: 'Test import',
          confirm: true,
        });
        expect(result.workspaceId).not.toBe(context);
        expect(
          await service.confirm(alice, context, {
            previewId: preview.previewId,
            name: 'Test import',
            confirm: true,
          }),
        ).toEqual(result);
        const balances = (
          await db.query<{ balance_minor: string }>(
            'SELECT balance_minor::text FROM public.account_balances WHERE workspace_id=$1 ORDER BY balance_minor',
            [result.workspaceId],
          )
        ).rows;
        expect(balances.map((b) => b.balance_minor)).toEqual(['2000', '7500']);
        expect(
          (await db.query('SELECT * FROM public.import_references')).rows,
        ).toHaveLength(5);
        await expect(
          service.preview(bob, context, {
            backupBase64: buffer.toString('base64'),
            dateOffset: '-06:00',
          }),
        ).rejects.toMatchObject({ status: 403 });
        expect(
          (
            await withUser(bob, async (client) =>
              client.query('SELECT * FROM public.import_runs', []),
            )
          ).rows,
        ).toHaveLength(0);
        // A malformed canonical plan must roll back the newly created space as well.
        const bad = parseBackup(buffer, '-06:00', 'bad');
        bad.accounts[0]!.expectedMinor = '123';
        const failedId = randomUUID();
        await expect(
          withUser(alice, (client) =>
            client.query(
              'SELECT private.import_money_manager($1,$2,$3,$4,$5,$6::jsonb,$7::jsonb,$8::jsonb)',
              [
                context,
                failedId,
                'Failure test',
                'a'.repeat(64),
                '-06:00',
                JSON.stringify(bad.accounts),
                JSON.stringify(bad.categories),
                JSON.stringify(bad.movements),
              ],
            ),
          ),
        ).rejects.toMatchObject({ code: '22023' });
        expect(
          (
            await db.query('SELECT * FROM public.workspaces WHERE id=$1', [
              failedId,
            ])
          ).rows,
        ).toHaveLength(0);
      } finally {
        service.onApplicationShutdown();
      }
    } finally {
      await db.close();
    }
  });
});
