import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
import type { PoolClient } from 'pg';
import type { DatabaseService } from '../database/database.service.js';
import { StatisticsService } from './statistics.service.js';
import { SettingsService } from '../settings/settings.service.js';
import { TransactionsService } from '../transactions/transactions.service.js';

describe('Statistics and settings with tenant PostgreSQL policies', () => {
  let db: PGlite,
    statistics: StatisticsService,
    settings: SettingsService,
    transactions: TransactionsService;
  const owner = randomUUID(),
    viewer = randomUUID(),
    outsider = randomUUID();
  const cash = randomUUID(),
    bank = randomUUID(),
    usd = randomUUID(),
    food = randomUUID(),
    salary = randomUUID();
  let workspace: string;
  async function withUser<T>(
    user: string,
    operation: (client: PoolClient) => Promise<T>,
  ): Promise<T> {
    await db.exec('BEGIN; SET LOCAL ROLE authenticated');
    try {
      await db.query("SELECT set_config('request.jwt.claim.sub',$1,true)", [
        user,
      ]);
      const result = await operation({
        query: async (sql: string, args?: unknown[]) => {
          const value = await db.query(sql, args);
          return {
            ...value,
            rowCount: value.rows.length || value.affectedRows,
          };
        },
      } as unknown as PoolClient);
      await db.exec('COMMIT');
      return result;
    } catch (error) {
      await db.exec('ROLLBACK');
      throw error;
    }
  }
  beforeAll(async () => {
    db = new PGlite();
    await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    for (const file of [
      '20261009000100_financial_foundation.sql',
      '20261009000200_account_operations.sql',
      '20261009000300_category_operations.sql',
      '20261009000400_transaction_operations.sql',
      '20261009000500_archive_operations.sql',
      '20261009000700_workspace_settings.sql',
    ]) {
      await db.exec(
        readFileSync(
          new URL(`../../../../supabase/migrations/${file}`, import.meta.url),
          'utf8',
        ),
      );
    }
    await db.query('INSERT INTO auth.users VALUES($1),($2),($3)', [
      owner,
      viewer,
      outsider,
    ]);
    workspace = (
      await db.query<{ workspace_id: string }>(
        'SELECT workspace_id FROM public.workspace_members WHERE user_id=$1',
        [owner],
      )
    ).rows[0]!.workspace_id;
    await db.query(
      "INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES($1,$2,'viewer')",
      [workspace, viewer],
    );
    await db.query(
      "INSERT INTO public.accounts(id,workspace_id,name,currency) VALUES($1,$4,'Cash','HNL'),($2,$4,'Bank','HNL'),($3,$4,'Dollars','USD')",
      [cash, bank, usd, workspace],
    );
    await db.query(
      "INSERT INTO public.categories(id,workspace_id,name,kind) VALUES($1,$3,'Food','expense'),($2,$3,'Salary','income')",
      [food, salary, workspace],
    );
    const database = { withUser } as unknown as DatabaseService;
    statistics = new StatisticsService(database);
    settings = new SettingsService(database);
    transactions = new TransactionsService(database);
    const create = (
      kind: 'income' | 'expense' | 'transfer',
      amountMinor: string,
      occurredAt: string,
      accountId = cash,
    ) =>
      transactions.create(owner, workspace, {
        operationId: randomUUID(),
        kind,
        amountMinor,
        occurredAt,
        accountId,
        note: '',
        ...(kind === 'transfer'
          ? { destinationAccountId: bank }
          : { categoryId: kind === 'income' ? salary : food }),
      });
    await create('income', '10000', '2026-10-01T06:00:00Z');
    await create('expense', '1500', '2026-11-01T05:59:59Z');
    await create('expense', '999', '2026-11-01T06:00:00Z');
    await create('expense', '300', '2026-10-02T12:00:00Z', usd);
    await create('transfer', '2000', '2026-10-02T12:00:00Z');
    const canceled = await create('expense', '100', '2026-10-03T12:00:00Z');
    await transactions.cancel(owner, workspace, canceled.id);
    await db.query('UPDATE public.accounts SET archived_at=now() WHERE id=$1', [
      cash,
    ]);
  }, 30000);
  afterAll(async () => {
    await db?.close();
  });
  it('separates currencies, honors local inclusive dates and archived history, excludes transfers and cancellations', async () => {
    const report = await statistics.report(viewer, workspace, {
      from: '2026-10-01',
      to: '2026-10-31',
    });
    expect(report.totals).toEqual([
      {
        currency: 'HNL',
        income: '10000',
        expense: '1500',
        net: '8500',
        count: 2,
      },
      { currency: 'USD', income: '0', expense: '300', net: '-300', count: 1 },
    ]);
    expect(report.monthly).toHaveLength(2);
    expect(report.categories).toHaveLength(3);
    const quiet = await statistics.report(owner, workspace, {
      from: '2026-09-01',
      to: '2026-10-31',
      currency: 'HNL',
    });
    expect(quiet.monthly[0]).toEqual({
      month: '2026-09',
      currency: 'HNL',
      income: '0',
      expense: '0',
      net: '0',
    });
    const filtered = await statistics.report(owner, workspace, {
      from: '2026-10-01',
      to: '2026-10-31',
      accountId: usd,
      currency: 'USD',
    });
    expect(filtered.totals).toEqual([report.totals[1]]);
    await expect(
      statistics.report(outsider, workspace, {
        from: '2026-10-01',
        to: '2026-10-31',
      }),
    ).rejects.toThrow();
    await expect(
      statistics.report(owner, workspace, {
        from: '2026-11-01',
        to: '2026-10-31',
      }),
    ).rejects.toThrow();
  });
  it('updates own profile and administrator workspace settings without changing financial data', async () => {
    await expect(
      settings.updateProfile(owner, {
        displayName: ' Personal ',
        timezone: 'UTC',
      }),
    ).resolves.toMatchObject({ display_name: 'Personal', timezone: 'UTC' });
    await expect(
      settings.updateProfile(owner, {
        displayName: 'Personal',
        timezone: 'invalid',
      }),
    ).rejects.toThrow();
    await expect(
      settings.updateWorkspace(viewer, workspace, {
        name: 'Denied',
        baseCurrency: 'EUR',
      }),
    ).rejects.toThrow();
    await expect(
      settings.updateWorkspace(outsider, workspace, {
        name: 'Denied',
        baseCurrency: 'EUR',
      }),
    ).rejects.toThrow();
    await expect(
      settings.updateWorkspace(owner, workspace, {
        name: 'New name',
        baseCurrency: 'EUR',
      }),
    ).resolves.toMatchObject({ name: 'New name', base_currency: 'EUR' });
    expect(
      (
        await db.query<{ currency: string }>(
          'SELECT currency FROM public.accounts WHERE id=$1',
          [cash],
        )
      ).rows[0]!.currency,
    ).toBe('HNL');
    const denied = await withUser(viewer, (client) =>
      client.query(
        "UPDATE public.workspaces SET name='Bypassed API' WHERE id=$1 RETURNING id",
        [workspace],
      ),
    );
    expect(denied.rows).toEqual([]);
  });
});
