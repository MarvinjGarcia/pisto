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
      '20261017000100_account_styles.sql',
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
  it('buckets the series by day, week or month in the profile timezone and keeps quiet periods at zero', async () => {
    const days = await statistics.report(owner, workspace, {
      from: '2026-10-30',
      to: '2026-11-02',
      granularity: 'day',
    });
    expect(days.granularity).toBe('day');
    // 2026-11-01T05:59:59Z is still 31 October in Honduras (UTC-6).
    expect(
      days.series.map((p) => [p.period, p.currency, p.expense, p.income]),
    ).toEqual([
      ['2026-10-30', 'HNL', '0', '0'],
      ['2026-10-31', 'HNL', '1500', '0'],
      ['2026-11-01', 'HNL', '999', '0'],
      ['2026-11-02', 'HNL', '0', '0'],
    ]);
    const weeks = await statistics.report(owner, workspace, {
      from: '2026-10-01',
      to: '2026-10-31',
      granularity: 'week',
    });
    expect(
      weeks.series.map((p) => [p.period, p.currency, p.income, p.expense]),
    ).toEqual([
      ['2026-09-28', 'HNL', '10000', '0'],
      ['2026-09-28', 'USD', '0', '300'],
      ['2026-10-05', 'HNL', '0', '0'],
      ['2026-10-05', 'USD', '0', '0'],
      ['2026-10-12', 'HNL', '0', '0'],
      ['2026-10-12', 'USD', '0', '0'],
      ['2026-10-19', 'HNL', '0', '0'],
      ['2026-10-19', 'USD', '0', '0'],
      ['2026-10-26', 'HNL', '0', '1500'],
      ['2026-10-26', 'USD', '0', '0'],
    ]);
    const months = await statistics.report(owner, workspace, {
      from: '2026-10-01',
      to: '2026-11-30',
    });
    expect(months.granularity).toBe('month');
    expect(months.series.map((p) => p.period)).toEqual([
      '2026-10-01',
      '2026-10-01',
      '2026-11-01',
      '2026-11-01',
    ]);
    // The older `monthly` field is the same data under its original shape.
    expect(months.monthly).toEqual(
      months.series.map(({ period, ...rest }) => ({
        month: period.slice(0, 7),
        ...rest,
      })),
    );
    // Whatever the bucket, the series adds up to the totals and never mixes currencies.
    for (const report of [days, weeks, months]) {
      for (const total of report.totals) {
        const sum = (field: 'income' | 'expense') =>
          report.series
            .filter((p) => p.currency === total.currency)
            .reduce((acc, p) => acc + BigInt(p[field]), 0n);
        expect(sum('income').toString()).toBe(total.income);
        expect(sum('expense').toString()).toBe(total.expense);
      }
    }
  });

  it('compares with the preceding range of the same length, per currency', async () => {
    const report = await statistics.report(viewer, workspace, {
      from: '2026-11-01',
      to: '2026-11-30',
      compare: 'previous',
    });
    expect(report.totals).toEqual([
      { currency: 'HNL', income: '0', expense: '999', net: '-999', count: 1 },
    ]);
    expect(report.previous).toMatchObject({
      from: '2026-10-02',
      to: '2026-10-31',
      totals: [
        {
          currency: 'HNL',
          income: '0',
          expense: '1500',
          net: '-1500',
          count: 1,
        },
        { currency: 'USD', income: '0', expense: '300', net: '-300', count: 1 },
      ],
    });
    expect(report.previous?.categories).toHaveLength(2);
    const plain = await statistics.report(viewer, workspace, {
      from: '2026-11-01',
      to: '2026-11-30',
    });
    expect('previous' in plain).toBe(false);
  });

  it('refuses ranges that would return more points than documented', async () => {
    await expect(
      statistics.report(owner, workspace, {
        from: '2025-01-01',
        to: '2026-12-31',
        granularity: 'day',
      }),
    ).rejects.toThrow(/Too many points/);
    await expect(
      statistics.report(owner, workspace, {
        from: '2017-01-01',
        to: '2026-12-31',
        granularity: 'week',
      }),
    ).rejects.toThrow(/Too many points/);
    await expect(
      statistics.report(owner, workspace, {
        from: '2017-01-01',
        to: '2026-12-31',
        granularity: 'month',
      }),
    ).resolves.toMatchObject({ granularity: 'month' });
  });

  it('builds the balance series from every entry of the included accounts, not only income and expense', async () => {
    const daily = await statistics.balanceSeries(viewer, workspace, {
      from: '2026-10-31',
      to: '2026-11-02',
    });
    expect(daily.granularity).toBe('day');
    // HNL: 10,000 income - 1,500 - 999; the transfer between two included accounts
    // nets to zero and the cancelled expense never counted.
    expect(daily.series).toEqual([
      {
        currency: 'HNL',
        start: '10000',
        points: [
          { period: '2026-10-31', end: '2026-10-31', balance: '8500' },
          { period: '2026-11-01', end: '2026-11-01', balance: '7501' },
          { period: '2026-11-02', end: '2026-11-02', balance: '7501' },
        ],
      },
      {
        currency: 'USD',
        start: '-300',
        points: [
          { period: '2026-10-31', end: '2026-10-31', balance: '-300' },
          { period: '2026-11-01', end: '2026-11-01', balance: '-300' },
          { period: '2026-11-02', end: '2026-11-02', balance: '-300' },
        ],
      },
    ]);
    // The balance of the account matches the account_balances view the app shows.
    const viewBalances = await db.query<{ currency: string; total: string }>(
      `SELECT b.currency, sum(b.balance_minor)::text AS total
       FROM public.account_balances b JOIN public.accounts a ON a.id=b.account_id
       WHERE a.include_in_total GROUP BY b.currency ORDER BY b.currency`,
    );
    expect(viewBalances.rows).toEqual([
      { currency: 'HNL', total: '7501' },
      { currency: 'USD', total: '-300' },
    ]);
    const bankSeries = await statistics.balanceSeries(owner, workspace, {
      from: '2026-10-02',
      to: '2026-10-03',
      accountId: bank,
      currency: 'HNL',
    });
    expect(bankSeries.series).toEqual([
      {
        currency: 'HNL',
        start: '0',
        points: [
          { period: '2026-10-02', end: '2026-10-02', balance: '2000' },
          { period: '2026-10-03', end: '2026-10-03', balance: '2000' },
        ],
      },
    ]);
  });

  it('cuts the last period at the requested end date and leaves out accounts excluded from the total', async () => {
    const hidden = randomUUID();
    await db.query(
      "INSERT INTO public.accounts(id,workspace_id,name,currency,include_in_total) VALUES($1,$2,'Hidden','HNL',false)",
      [hidden, workspace],
    );
    await transactions.create(owner, workspace, {
      operationId: randomUUID(),
      kind: 'expense',
      amountMinor: '5000',
      occurredAt: '2026-12-15T12:00:00Z',
      accountId: hidden,
      note: '',
      categoryId: food,
    });
    const weekly = await statistics.balanceSeries(owner, workspace, {
      from: '2026-12-14',
      to: '2026-12-16',
      granularity: 'week',
    });
    expect(weekly.series).toEqual([
      {
        currency: 'HNL',
        start: '7501',
        points: [{ period: '2026-12-14', end: '2026-12-16', balance: '7501' }],
      },
      {
        currency: 'USD',
        start: '-300',
        points: [{ period: '2026-12-14', end: '2026-12-16', balance: '-300' }],
      },
    ]);
    const only = await statistics.balanceSeries(owner, workspace, {
      from: '2026-12-14',
      to: '2026-12-16',
      accountId: hidden,
    });
    expect(only.series[0]).toMatchObject({
      currency: 'HNL',
      start: '0',
      points: [
        { period: '2026-12-14', balance: '0' },
        { period: '2026-12-15', balance: '-5000' },
        { period: '2026-12-16', balance: '-5000' },
      ],
    });
    await expect(
      statistics.balanceSeries(outsider, workspace, {
        from: '2026-12-14',
        to: '2026-12-16',
      }),
    ).rejects.toThrow();
    await expect(
      statistics.balanceSeries(owner, workspace, {
        from: '2026-12-16',
        to: '2026-12-14',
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
  it('accepts every timezone the mobile picker offers', async () => {
    // The app lists a fixed catalogue; the API must take each one (Node and PostgreSQL).
    const source = readFileSync(
      new URL(
        '../../../mobile/lib/core/catalogs/timezones.dart',
        import.meta.url,
      ),
      'utf8',
    );
    const zones = [...source.matchAll(/TimezoneInfo\('([^']+)'/g)].map(
      (match) => match[1]!,
    );
    expect(zones.length).toBeGreaterThanOrEqual(90);
    expect(new Set(zones).size).toBe(zones.length);
    for (const timezone of zones) {
      await expect(
        settings.updateProfile(owner, { displayName: 'Personal', timezone }),
        timezone,
      ).resolves.toMatchObject({ timezone });
    }
  });
  it('answers a year of real-scale data (1,324 movements, 47 categories) in well under a second', async () => {
    const heavy = randomUUID();
    await db.query('INSERT INTO auth.users VALUES($1)', [heavy]);
    const space = (
      await db.query<{ workspace_id: string }>(
        'SELECT workspace_id FROM public.workspace_members WHERE user_id=$1',
        [heavy],
      )
    ).rows[0]!.workspace_id;
    const account = randomUUID();
    await db.query(
      "INSERT INTO public.accounts(id,workspace_id,name,currency) VALUES($1,$2,'Main','HNL')",
      [account, space],
    );
    await db.exec(`BEGIN;
      INSERT INTO public.categories(id,workspace_id,name,kind)
        SELECT gen_random_uuid(), '${space}', 'Gasto ' || g, 'expense' FROM generate_series(1,47) g;
      INSERT INTO public.categories(id,workspace_id,name,kind) VALUES(gen_random_uuid(), '${space}', 'Sueldo', 'income');
      WITH expense_ids AS (
        SELECT id, row_number() OVER (ORDER BY name) AS rn FROM public.categories
        WHERE workspace_id='${space}' AND kind='expense'
      ), income_id AS (
        SELECT id FROM public.categories WHERE workspace_id='${space}' AND kind='income'
      ), tx AS (
        INSERT INTO public.financial_transactions(id,workspace_id,kind,category_id,occurred_at,created_by,idempotency_key)
        SELECT gen_random_uuid(), '${space}', CASE WHEN n % 12 = 0 THEN 'income' ELSE 'expense' END,
          CASE WHEN n % 12 = 0 THEN (SELECT id FROM income_id)
               ELSE (SELECT id FROM expense_ids WHERE rn = n % 47 + 1) END,
          '2026-01-01T12:00:00Z'::timestamptz + ((n * 7) % 365) * interval '1 day',
          '${heavy}', gen_random_uuid()
        FROM generate_series(1,1324) n RETURNING id, kind
      )
      INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
        SELECT '${space}', id, '${account}', 'HNL', CASE WHEN kind='income' THEN 2500000 ELSE -(10000 + length(id::text)) END FROM tx;
      COMMIT;`);
    const started = performance.now();
    const report = await statistics.report(heavy, space, {
      from: '2026-01-01',
      to: '2026-12-31',
      granularity: 'day',
      compare: 'previous',
    });
    const balance = await statistics.balanceSeries(heavy, space, {
      from: '2026-01-01',
      to: '2026-12-31',
    });
    const done = performance.now();
    expect(report.totals[0]!.count).toBe(1324);
    expect(report.categories.length).toBe(48);
    expect(report.series).toHaveLength(365);
    expect(balance.series[0]!.points).toHaveLength(365);
    // Last balance = sum of every signed amount, exactly (BigInt, no rounding).
    const total = (
      await db.query<{ sum: string }>(
        'SELECT sum(e.amount_minor)::text AS sum FROM public.transaction_entries e WHERE e.workspace_id=$1',
        [space],
      )
    ).rows[0]!.sum;
    expect(balance.series[0]!.points.at(-1)!.balance).toBe(total);
    expect(done - started).toBeLessThan(3000);
  }, 60000);
  it('splits one category by the notes it was written with, consistently with the report', async () => {
    const chef = randomUUID();
    await db.query('INSERT INTO auth.users VALUES($1)', [chef]);
    const space = (
      await db.query<{ workspace_id: string }>(
        'SELECT workspace_id FROM public.workspace_members WHERE user_id=$1',
        [chef],
      )
    ).rows[0]!.workspace_id;
    const [hnl, bankHnl, dollars] = [randomUUID(), randomUUID(), randomUUID()];
    const [streaming, other, pay] = [randomUUID(), randomUUID(), randomUUID()];
    await db.query(
      "INSERT INTO public.accounts(id,workspace_id,name,currency) VALUES($1,$4,'Cash','HNL'),($2,$4,'Bank','HNL'),($3,$4,'Dollars','USD')",
      [hnl, bankHnl, dollars, space],
    );
    await db.query(
      "INSERT INTO public.categories(id,workspace_id,name,kind) VALUES($1,$4,'Streaming','expense'),($2,$4,'Other','expense'),($3,$4,'Pay','income')",
      [streaming, other, pay, space],
    );
    const add = (
      note: string,
      amountMinor: string,
      occurredAt: string,
      changes: {
        accountId?: string;
        categoryId?: string;
        kind?: 'income' | 'expense';
      } = {},
    ) =>
      transactions.create(chef, space, {
        operationId: randomUUID(),
        kind: changes.kind ?? 'expense',
        accountId: changes.accountId ?? hnl,
        categoryId: changes.categoryId ?? streaming,
        amountMinor,
        occurredAt,
        note,
      });
    // Dentro de octubre (hora de Tegucigalpa), en lempiras y en «Streaming».
    await add('Netflix', '14900', '2026-10-05T12:00:00-06:00');
    await add('NETFLIX ', '14900', '2026-10-20T12:00:00-06:00', {
      accountId: bankHnl,
    });
    await add('Spotify', '9900', '2026-10-06T12:00:00-06:00');
    await add('Disney+', '12000', '2026-10-07T12:00:00-06:00');
    await add('Max', '8000', '2026-10-08T12:00:00-06:00');
    await add('Zeta', '8000', '2026-10-08T12:00:00-06:00');
    await add('Café', '400', '2026-10-12T12:00:00-06:00');
    await add('CAFE', '600', '2026-10-13T12:00:00-06:00');
    // Último instante de octubre en Tegucigalpa: todavía cuenta.
    await add('Boundary', '100', '2026-11-01T05:59:59Z');
    await add('', '500', '2026-10-09T12:00:00-06:00');
    await add(
      'Suscripción anual del plan familiar',
      '700',
      '2026-10-10T12:00:00-06:00',
    );
    // Fuera: anulada, fuera de fechas, otra moneda, otra categoría, otro tipo.
    const ghost = await add('Fantasma', '99999', '2026-10-11T12:00:00-06:00');
    await transactions.cancel(chef, space, ghost.id);
    await add('Late', '200', '2026-11-01T06:00:00Z');
    await add('Netflix', '777', '2026-09-30T12:00:00-06:00');
    await add('Netflix', '1000', '2026-10-05T12:00:00-06:00', {
      accountId: dollars,
    });
    await add('Netflix', '5555', '2026-10-05T12:00:00-06:00', {
      categoryId: other,
    });
    await add('Sueldo', '25000', '2026-10-05T12:00:00-06:00', {
      kind: 'income',
      categoryId: pay,
    });
    const range = { from: '2026-10-01', to: '2026-10-31' };
    const notes = (
      changes: Partial<Parameters<StatisticsService['categoryNotes']>[2]> = {},
    ) =>
      statistics.categoryNotes(chef, space, {
        ...range,
        kind: 'expense',
        categoryId: streaming,
        currency: 'HNL',
        limit: 20,
        ...changes,
      });
    const full = await notes();
    // Por importe, de mayor a menor; a igualdad, por veces y por nota (Max antes
    // que Zeta). «Netflix» en tres grafías es una sola, con la más reciente.
    expect(full.items).toEqual([
      { note: 'NETFLIX', amount: '29800', count: 2 },
      { note: 'Disney+', amount: '12000', count: 1 },
      { note: 'Spotify', amount: '9900', count: 1 },
      { note: 'Max', amount: '8000', count: 1 },
      { note: 'Zeta', amount: '8000', count: 1 },
      { note: 'CAFE', amount: '1000', count: 2 },
      { note: 'Boundary', amount: '100', count: 1 },
    ]);
    // Las vacías y las frases largas no son un detalle: van juntas.
    expect(full.unnamed).toEqual({ amount: '1200', count: 2 });
    expect(full.rest).toEqual({ amount: '0', count: 0 });
    expect(full.total).toEqual({ amount: '70000', count: 11 });
    expect(full).toMatchObject({
      kind: 'expense',
      categoryId: streaming,
      currency: 'HNL',
      from: range.from,
      to: range.to,
    });
    // Lo que no cabe en el límite se resume en «rest»; el total no cambia.
    const top = await notes({ limit: 3 });
    expect(top.items.map((item) => item.note)).toEqual([
      'NETFLIX',
      'Disney+',
      'Spotify',
    ]);
    expect(top.rest).toEqual({ amount: '17100', count: 5 });
    expect(top.total).toEqual(full.total);
    // Mismo importe y número de movimientos que la categoría en el reporte.
    const report = await statistics.report(chef, space, {
      ...range,
      currency: 'HNL',
    });
    expect(report.categories.find((row) => row.id === streaming)).toMatchObject(
      { amount: full.total.amount, count: full.total.count },
    );
    // Cuenta, moneda y tipo acotan.
    expect(await notes({ accountId: bankHnl })).toMatchObject({
      items: [{ note: 'NETFLIX', amount: '14900', count: 1 }],
      total: { amount: '14900', count: 1 },
    });
    expect((await notes({ currency: 'USD' })).items).toEqual([
      { note: 'Netflix', amount: '1000', count: 1 },
    ]);
    expect((await notes({ kind: 'income', categoryId: pay })).items).toEqual([
      { note: 'Sueldo', amount: '25000', count: 1 },
    ]);
    // Una categoría de otro tipo, sin movimientos o ajena: lista vacía.
    for (const changes of [
      { kind: 'income' as const },
      { categoryId: randomUUID() },
    ]) {
      expect(await notes(changes)).toMatchObject({
        items: [],
        unnamed: { amount: '0', count: 0 },
        total: { amount: '0', count: 0 },
      });
    }
    // Rangos imposibles y espacios ajenos se rechazan como en el reporte.
    await expect(
      notes({ from: '2026-10-31', to: '2026-10-01' }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      statistics.categoryNotes(outsider, space, {
        ...range,
        kind: 'expense',
        categoryId: streaming,
        currency: 'HNL',
        limit: 8,
      }),
    ).rejects.toMatchObject({ status: 404 });
  });
});
