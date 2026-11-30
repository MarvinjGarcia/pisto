import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
import type { PoolClient } from 'pg';
import type { DatabaseService } from '../database/database.service.js';
import { TransactionsService, foldSearchText } from './transactions.service.js';
import { AccountsService } from '../accounts/accounts.service.js';
import { CategoriesService } from '../categories/categories.service.js';
import {
  MovementQueryDto,
  NoteSuggestionsQueryDto,
  type CreateMovementDto,
} from './transactions.dto.js';

describe('TransactionsService with real PostgreSQL semantics', () => {
  let db: PGlite, service: TransactionsService;
  const alice = randomUUID(),
    bob = randomUUID(),
    cash = randomUUID(),
    bank = randomUUID(),
    usd = randomUUID(),
    food = randomUUID(),
    salary = randomUUID(),
    foreign = randomUUID();
  let wa: string, wb: string;
  const withUser = async <T>(
    user: string,
    operation: (client: PoolClient) => Promise<T>,
    repeatable = false,
  ): Promise<T> => {
    await db.exec(
      repeatable ? 'BEGIN ISOLATION LEVEL REPEATABLE READ' : 'BEGIN',
    );
    try {
      await db.exec('SET LOCAL ROLE authenticated');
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
  const balance = async (id: string) =>
    String(
      (
        await db.query<{ balance_minor: string }>(
          'SELECT balance_minor::text FROM public.account_balances WHERE account_id=$1',
          [id],
        )
      ).rows[0].balance_minor,
    );
  const request = (changes: Partial<CreateMovementDto> = {}) =>
    ({
      operationId: randomUUID(),
      kind: 'expense',
      accountId: cash,
      categoryId: food,
      amountMinor: '1500',
      occurredAt: '2026-10-09T12:00:00-06:00',
      note: 'Almuerzo',
      ...changes,
    }) satisfies CreateMovementDto;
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
      '20261010000200_transaction_restore.sql',
      '20261017000100_account_styles.sql',
      '20261111000100_account_wallet_design.sql',
      '20261111000300_account_wallet_patterns.sql',
      '20261113000100_account_card_details.sql',
    ]) {
      await db.exec(
        readFileSync(
          new URL(`../../../../supabase/migrations/${file}`, import.meta.url),
          'utf8',
        ),
      );
    }
    await db.query('INSERT INTO auth.users VALUES($1),($2)', [alice, bob]);
    const members = (
      await db.query<{ user_id: string; workspace_id: string }>(
        'SELECT user_id,workspace_id FROM public.workspace_members',
      )
    ).rows;
    wa = members.find((row) => row.user_id === alice)!.workspace_id;
    wb = members.find((row) => row.user_id === bob)!.workspace_id;
    await db.query(
      `INSERT INTO public.accounts(id,workspace_id,name,currency) VALUES ($1,$4,'Cash','HNL'),($2,$4,'Bank','HNL'),($3,$4,'USD','USD'),($5,$6,'Foreign','HNL')`,
      [cash, bank, usd, wa, foreign, wb],
    );
    await db.query(
      `INSERT INTO public.categories(id,workspace_id,name,kind) VALUES($1,$3,'Food','expense'),($2,$3,'Salary','income')`,
      [food, salary, wa],
    );
    service = new TransactionsService({
      withUser,
    } as unknown as DatabaseService);
    // Base PGlite con todas las migraciones, como en las estadísticas.
  }, 30000);
  afterAll(async () => {
    await db?.close();
  });

  it('completes income, expense, transfer, edits, cancellation, filters and exact summaries', async () => {
    const income = request({
      kind: 'income',
      categoryId: salary,
      amountMinor: '10000',
      note: 'Salary',
    });
    await service.create(alice, wa, income);
    await service.create(alice, wa, income);
    const expense = request();
    await service.create(alice, wa, expense);
    const transfer = request({
      kind: 'transfer',
      categoryId: undefined,
      destinationAccountId: bank,
      amountMinor: '2000',
      note: 'Deposit',
    });
    await service.create(alice, wa, transfer);
    expect(await balance(cash)).toBe('6500');
    expect(await balance(bank)).toBe('2000');
    let listed = await service.list(alice, wa, new MovementQueryDto());
    expect(listed.total).toBe(3);
    expect(listed.summary).toEqual([
      { currency: 'HNL', income_minor: '10000', expense_minor: '1500' },
    ]);
    const { operationId: _operationId, ...changes } = expense;
    await service.update(alice, wa, expense.operationId, {
      ...changes,
      amountMinor: '1000',
      note: 'Corrected',
    });
    await service.update(alice, wa, expense.operationId, {
      ...changes,
      amountMinor: '1000',
      note: 'Corrected',
    });
    expect(await balance(cash)).toBe('7000');
    // A delayed retry of the original create still returns the existing, edited record.
    expect((await service.create(alice, wa, expense)).note).toBe('Corrected');
    expect(await balance(cash)).toBe('7000');
    await service.cancel(alice, wa, transfer.operationId);
    await service.cancel(alice, wa, transfer.operationId);
    expect(await balance(cash)).toBe('9000');
    expect(await balance(bank)).toBe('0');
    listed = await service.list(alice, wa, new MovementQueryDto());
    expect(listed.total).toBe(2);
    expect(listed.summary[0].expense_minor).toBe('1000');
    const all = await service.list(
      alice,
      wa,
      Object.assign(new MovementQueryDto(), {
        includeCancelled: true,
        limit: 1,
        offset: 1,
      }),
    );
    expect(all.total).toBe(3);
    expect(all.items).toHaveLength(1);
    const filtered = await service.list(
      alice,
      wa,
      Object.assign(new MovementQueryDto(), {
        kind: 'expense',
        categoryId: food,
        accountId: cash,
        from: '2026-10-09T00:00:00-06:00',
        to: '2026-10-10T00:00:00-06:00',
      }),
    );
    expect(filtered.total).toBe(1);
    expect(filtered.items[0].entries[0].amount_minor).toBe('-1000');
    const old = (
      await service.revisions(alice, wa, expense.operationId)
    )[0] as { snapshot: { entries: { amount_minor: string }[]; note: string } };
    expect(old.snapshot.entries[0].amount_minor).toBe('-1500');
    expect(old.snapshot.note).toBe('Almuerzo');
    expect(
      await service.revisions(alice, wa, transfer.operationId),
    ).toHaveLength(1);
    expect(
      await service.revisions(alice, wa, expense.operationId),
    ).toHaveLength(1);
    await expect(
      service.update(alice, wa, transfer.operationId, {
        ...changes,
        kind: 'transfer',
        categoryId: undefined,
        destinationAccountId: bank,
      }),
    ).rejects.toMatchObject({ status: 409 });
  });
  it('rejects invalid relationships, amounts and edits without changing balances', async () => {
    const before = await balance(cash);
    for (const data of [
      request({ categoryId: salary }),
      request({ accountId: foreign }),
      request({
        kind: 'transfer',
        categoryId: undefined,
        destinationAccountId: cash,
      }),
      request({
        kind: 'transfer',
        categoryId: undefined,
        destinationAccountId: usd,
      }),
      request({
        kind: 'transfer',
        categoryId: food,
        destinationAccountId: bank,
      }),
      request({ categoryId: undefined }),
      request({ amountMinor: '0' }),
      request({ amountMinor: '9007199254740992' }),
    ]) {
      await expect(service.create(alice, wa, data)).rejects.toMatchObject({
        status: 400,
      });
    }
    expect(await balance(cash)).toBe(before);
    const expenses = await service.list(
      alice,
      wa,
      Object.assign(new MovementQueryDto(), { kind: 'expense' }),
    );
    const expense = expenses.items[0];
    await expect(
      service.update(alice, wa, expense.id, {
        ...request({}),
        kind: 'income',
        categoryId: salary,
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.update(alice, wa, expense.id, {
        ...request(),
        accountId: foreign,
      }),
    ).rejects.toMatchObject({ status: 400 });
    expect(await balance(cash)).toBe(before);
    expect(await service.revisions(alice, wa, expense.id)).toHaveLength(1);
    await expect(
      service.create(
        alice,
        wa,
        request({ operationId: expense.id, note: 'Different request' }),
      ),
    ).rejects.toMatchObject({ status: 409 });
  });
  it('archives and restores resources without losing balances, history or tenant protection', async () => {
    const database = { withUser } as unknown as DatabaseService;
    const accounts = new AccountsService(database),
      categories = new CategoriesService(database);
    const id = randomUUID(),
      categoryId = randomUUID();
    await accounts.create(alice, wa, {
      operationId: id,
      name: 'Archive test',
      kind: 'cash',
      currency: 'HNL',
      openingBalanceMinor: '10000',
      includeInTotal: true,
    });
    await categories.create(alice, wa, {
      operationId: categoryId,
      name: 'Archive food',
      kind: 'expense',
      color: '#18864b',
      icon: 'tag',
    });
    const data = request({ accountId: id, categoryId, amountMinor: '1000' });
    const movement = await service.create(alice, wa, data);
    const archived = await accounts.setArchived(alice, wa, id, true);
    expect(archived.archived_at).not.toBeNull();
    expect(
      (await accounts.setArchived(alice, wa, id, true)).archived_at,
    ).toEqual(archived.archived_at);
    expect((await accounts.list(alice, wa)).some((a) => a.id === id)).toBe(
      false,
    );
    expect(
      (await accounts.list(alice, wa, 'archived')).find((a) => a.id === id)
        ?.balance_minor,
    ).toBe('9000');
    expect(
      (await accounts.list(alice, wa, 'all')).find((a) => a.id === id)
        ?.include_in_total,
    ).toBe(true);
    await expect(
      service.create(alice, wa, { ...data, operationId: randomUUID() }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      accounts.setArchived(bob, wa, id, false),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      accounts.setArchived(alice, wb, id, false),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      accounts.update(alice, wa, id, {
        name: 'Changed',
        kind: 'bank',
        includeInTotal: false,
      }),
    ).rejects.toMatchObject({ status: 404 });
    await categories.setArchived(alice, wa, categoryId, true);
    expect(
      (await categories.list(alice, wa)).some((c) => c.id === categoryId),
    ).toBe(false);
    expect(
      (await categories.list(alice, wa, 'archived')).some(
        (c) => c.id === categoryId,
      ),
    ).toBe(true);
    await expect(
      categories.setArchived(bob, wa, categoryId, false),
    ).rejects.toMatchObject({ status: 403 });
    await accounts.setArchived(alice, wa, id, false);
    await expect(
      service.create(alice, wa, { ...data, operationId: randomUUID() }),
    ).rejects.toMatchObject({ status: 400 });
    expect(
      (
        await service.list(
          alice,
          wa,
          Object.assign(new MovementQueryDto(), { accountId: id }),
        )
      ).items.some((t) => t.id === movement.id),
    ).toBe(true);
    // Cancel remains legal on archived resources and preserves the original entries.
    await service.cancel(alice, wa, movement.id);
    expect(await balance(id)).toBe('10000');
    await categories.setArchived(alice, wa, categoryId, false);
    await service.create(alice, wa, { ...data, operationId: randomUUID() });
    expect(await balance(id)).toBe('9000');
    await expect(
      withUser(alice, (client) =>
        client.query(
          'UPDATE public.accounts SET archived_at=now() WHERE id=$1',
          [id],
        ),
      ),
    ).rejects.toMatchObject({ code: '42501' });
    // Keep the shared fixture's earlier expected movement count unchanged.
    await db.exec('BEGIN');
    await db.query(
      'DELETE FROM public.transaction_revisions WHERE transaction_id IN (SELECT id FROM public.financial_transactions WHERE category_id=$1)',
      [categoryId],
    );
    await db.query(
      'DELETE FROM public.transaction_entries WHERE account_id=$1',
      [id],
    );
    await db.query(
      'DELETE FROM public.financial_transactions WHERE category_id=$1 OR id=$2',
      [categoryId, id],
    );
    await db.query('DELETE FROM public.accounts WHERE id=$1', [id]);
    await db.query('DELETE FROM public.categories WHERE id=$1', [categoryId]);
    await db.exec('COMMIT');
  });
  it('enforces tenant isolation and read-only memberships on movements and audit records', async () => {
    const movement = (await service.list(alice, wa, new MovementQueryDto()))
      .items[0];
    await expect(
      service.list(bob, wa, new MovementQueryDto()),
    ).rejects.toMatchObject({ status: 404 });
    await expect(service.create(bob, wa, request())).rejects.toMatchObject({
      status: 403,
    });
    await expect(service.cancel(bob, wa, movement.id)).rejects.toMatchObject({
      status: 403,
    });
    await expect(service.revisions(bob, wb, movement.id)).rejects.toMatchObject(
      { status: 404 },
    );
    await db.query(
      "INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES($1,$2,'viewer')",
      [wa, bob],
    );
    expect((await service.list(bob, wa, new MovementQueryDto())).total).toBe(2);
    const resources = { withUser } as unknown as DatabaseService;
    await expect(
      new AccountsService(resources).setArchived(bob, wa, cash, true),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      new CategoriesService(resources).setArchived(bob, wa, food, true),
    ).rejects.toMatchObject({ status: 403 });
    await expect(service.create(bob, wa, request())).rejects.toMatchObject({
      status: 403,
    });
    await expect(
      service.update(bob, wa, movement.id, request()),
    ).rejects.toMatchObject({ status: 403 });
    await expect(service.cancel(bob, wa, movement.id)).rejects.toMatchObject({
      status: 403,
    });
    await expect(
      withUser(alice, async (client) =>
        client.query('DELETE FROM public.financial_transactions WHERE id=$1', [
          movement.id,
        ]),
      ),
    ).rejects.toMatchObject({ code: '42501' });
    await expect(
      withUser(alice, async (client) =>
        client.query(
          "SELECT private.record_transaction_revision($1,$2,'edit')",
          [wa, movement.id],
        ),
      ),
    ).rejects.toMatchObject({ code: '42501' });
    await db.exec('SET ROLE anon');
    await expect(
      db.query('SELECT * FROM public.transaction_revisions'),
    ).rejects.toMatchObject({ code: '42501' });
    await db.exec('RESET ROLE');
  });

  it('restores a cancelled movement with exact balances, audit and permissions', async () => {
    const data = request({ amountMinor: '2500', note: 'Pizza' });
    await service.create(alice, wa, data);
    const start = await balance(cash);
    await service.cancel(alice, wa, data.operationId);
    expect(await balance(cash)).toBe(String(Number(start) + 2500));
    const restored = await service.restore(alice, wa, data.operationId);
    expect(restored.deleted_at).toBeNull();
    expect(await balance(cash)).toBe(start);
    // Un reintento no duplica el historial ni mueve los saldos.
    await service.restore(alice, wa, data.operationId);
    expect(await balance(cash)).toBe(start);
    expect(
      (
        (await service.revisions(alice, wa, data.operationId)) as {
          action: string;
        }[]
      ).map((revision) => revision.action),
    ).toEqual(['cancel', 'restore']);
    // Restaurado, vuelve a poder corregirse; se puede anular y restaurar otra vez.
    const { operationId: _operationId, ...changes } = data;
    await service.update(alice, wa, data.operationId, {
      ...changes,
      note: 'Pizza grande',
    });
    await service.cancel(alice, wa, data.operationId);
    await service.restore(alice, wa, data.operationId);
    expect(await balance(cash)).toBe(start);
    // Solo quien puede escribir en ese espacio; nunca en otro espacio.
    await expect(
      service.restore(bob, wa, data.operationId),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      service.restore(bob, wb, data.operationId),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      service.restore(alice, wa, randomUUID()),
    ).rejects.toMatchObject({ status: 404 });
  });
  it('does not restore into an archived account, nor an opening balance', async () => {
    const accounts = new AccountsService({
      withUser,
    } as unknown as DatabaseService);
    const temp = randomUUID();
    await db.query(
      "INSERT INTO public.accounts(id,workspace_id,name,currency) VALUES($1,$2,'Temporal','HNL')",
      [temp, wa],
    );
    const data = request({ accountId: temp, amountMinor: '300' });
    await service.create(alice, wa, data);
    await service.cancel(alice, wa, data.operationId);
    await accounts.setArchived(alice, wa, temp, true);
    await expect(
      service.restore(alice, wa, data.operationId),
    ).rejects.toMatchObject({ status: 400 });
    expect(await balance(temp)).toBe('0');
    await accounts.setArchived(alice, wa, temp, false);
    await service.restore(alice, wa, data.operationId);
    expect(await balance(temp)).toBe('-300');
    // La apertura de saldo es inmutable: ni se anula ni se restaura.
    const opening = randomUUID();
    await withUser(alice, (client) =>
      client.query('SELECT private.create_account($1,$2,$3,$4,$5,$6,$7)', [
        wa,
        opening,
        'Con apertura',
        'cash',
        'HNL',
        '5000',
        true,
      ]),
    );
    const openingMovement = (
      await db.query<{ id: string }>(
        `SELECT t.id FROM public.financial_transactions t JOIN public.transaction_entries e ON e.transaction_id=t.id
         WHERE e.account_id=$1 AND t.kind='opening_balance'`,
        [opening],
      )
    ).rows[0].id;
    await expect(
      service.restore(alice, wa, openingMovement),
    ).rejects.toMatchObject({ status: 400 });
    // Se deja el espacio como estaba para no alterar las demás pruebas.
    await db.exec('BEGIN');
    await db.query(
      'DELETE FROM public.transaction_revisions WHERE transaction_id IN (SELECT transaction_id FROM public.transaction_entries WHERE account_id IN ($1,$2))',
      [temp, opening],
    );
    await db.query(
      'DELETE FROM public.transaction_entries WHERE account_id IN ($1,$2)',
      [temp, opening],
    );
    await db.query(
      'DELETE FROM public.financial_transactions WHERE id IN ($1,$2)',
      [data.operationId, openingMovement],
    );
    await db.query('DELETE FROM public.accounts WHERE id IN ($1,$2)', [
      temp,
      opening,
    ]);
    await db.exec('COMMIT');
  });
  it('searches note, category, account and kind without caring for case or accents', async () => {
    await service.create(
      alice,
      wa,
      request({ note: 'Pupusería La Peña', amountMinor: '700' }),
    );
    const search = async (q: string, extra: Partial<MovementQueryDto> = {}) =>
      service.list(
        alice,
        wa,
        Object.assign(new MovementQueryDto(), { q, ...extra }),
      );
    expect(foldSearchText('ÁÉÍÓÚÜÑ Peña')).toBe('aeiouun pena');
    for (const text of ['pena', 'PEÑA', 'peña', 'pupuseria', 'PUPUSERÍA la'])
      expect((await search(text)).total).toBe(1);
    // Categoría y cuenta.
    const byCategory = await search('food');
    expect(byCategory.total).toBeGreaterThanOrEqual(2);
    expect(
      byCategory.items.every((item) => item.category_name === 'Food'),
    ).toBe(true);
    expect((await search('cash')).total).toBeGreaterThanOrEqual(2);
    // Lo anulado solo aparece si se pide; las transferencias se encuentran por su nombre.
    expect((await search('bank')).total).toBe(0);
    expect((await search('bank', { includeCancelled: true })).total).toBe(1);
    expect(
      (await search('transferencia', { includeCancelled: true })).total,
    ).toBe(1);
    // Se combina con los demás filtros y con los totales.
    const combined = await search('pena', { kind: 'expense' });
    expect(combined.total).toBe(1);
    expect(combined.summary).toEqual([
      { currency: 'HNL', income_minor: '0', expense_minor: '700' },
    ]);
    expect((await search('pena', { kind: 'income' })).total).toBe(0);
    // Los comodines de LIKE y la inyección son texto literal.
    for (const text of ['%', '_', "'; DROP TABLE public.accounts;--"])
      expect((await search(text)).total).toBe(0);
    // Sin texto no filtra.
    expect(
      (await service.list(alice, wa, new MovementQueryDto())).total,
    ).toBeGreaterThanOrEqual(3);
  });
  it('keeps filtered totals exact with imported-sized data before ANALYZE', async () => {
    const query = Object.assign(new MovementQueryDto(), {
      kind: 'expense',
      accountId: cash,
    });
    const before = await service.list(alice, wa, query);
    await db.exec('BEGIN');
    await db.query(
      `WITH imported AS (
      INSERT INTO public.financial_transactions(workspace_id,kind,category_id,occurred_at,created_by,idempotency_key)
      SELECT $1,'expense',$2,now(),$3,gen_random_uuid() FROM generate_series(1,1324)
      RETURNING id
    ) INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      SELECT $1,id,$4,'HNL',-1 FROM imported`,
      [wa, food, alice, cash],
    );
    await db.exec('COMMIT');
    const after = await service.list(alice, wa, query);
    expect(after.total).toBe(before.total + 1324);
    expect(
      BigInt(
        after.summary.find((row) => row.currency === 'HNL')!.expense_minor,
      ),
    ).toBe(
      BigInt(
        before.summary.find((row) => row.currency === 'HNL')!.expense_minor,
      ) + 1324n,
    );
  });
  it('suggests the short notes already used in a category, grouped and ranked', async () => {
    const streaming = randomUUID();
    await new CategoriesService({
      withUser,
    } as unknown as DatabaseService).create(alice, wa, {
      operationId: streaming,
      name: 'Streaming',
      kind: 'expense',
      color: '#18864b',
      icon: 'tag',
    });
    const add = (note: string, day: string, changes = {}) =>
      service.create(
        alice,
        wa,
        request({
          categoryId: streaming,
          note,
          occurredAt: `${day}T12:00:00-06:00`,
          ...changes,
        }),
      );
    // «netflix» en tres grafías cuenta como una sola, y se muestra como se
    // escribió la última vez (sin los espacios de los extremos).
    await add('Netflix', '2026-08-05');
    await add('NETFLIX', '2026-09-05');
    await add('  netflix  ', '2026-10-10');
    await add('Spotify', '2026-09-20');
    await add('Spotify', '2026-10-20');
    // Las tildes y las mayúsculas tampoco separan.
    await add('Música', '2026-10-03');
    await add('MUSICA', '2026-10-04');
    await add('Max', '2026-10-25');
    await add('Disney+', '2026-11-01');
    // Fuera: vacías, frases largas y anuladas.
    await add('', '2026-10-01');
    await add('Suscripción anual del plan familiar', '2026-10-02');
    const ghost = await add('Fantasma', '2026-10-05');
    await service.cancel(alice, wa, ghost.id);
    // Otro tipo y otra categoría no se mezclan.
    await service.create(
      alice,
      wa,
      request({ kind: 'income', categoryId: salary, note: 'Sueldo' }),
    );
    await service.create(
      alice,
      wa,
      request({
        kind: 'transfer',
        categoryId: undefined,
        destinationAccountId: bank,
        note: 'Pago de tarjeta',
      }),
    );
    const suggest = async (
      changes: Partial<NoteSuggestionsQueryDto> = {},
      user = alice,
      workspace = wa,
    ) =>
      (
        await service.noteSuggestions(
          user,
          workspace,
          Object.assign(new NoteSuggestionsQueryDto(), {
            kind: 'expense',
            categoryId: streaming,
            ...changes,
          }),
        )
      ).items;
    const found = await suggest();
    // Más usadas primero; a igualdad, la más reciente: Netflix (3), Spotify (2,
    // 20 oct), MUSICA (2, 4 oct), y luego las de una vez, Disney+ (1 nov) y
    // Max (25 oct).
    expect(found.map((item) => item.note)).toEqual([
      'netflix',
      'Spotify',
      'MUSICA',
      'Disney+',
      'Max',
    ]);
    expect(found.map((item) => item.uses)).toEqual([3, 2, 2, 1, 1]);
    expect(new Date(found[0].last_used_at).toISOString()).toBe(
      '2026-10-10T18:00:00.000Z',
    );
    // El límite recorta por el final.
    expect((await suggest({ limit: 2 })).map((item) => item.note)).toEqual([
      'netflix',
      'Spotify',
    ]);
    // Una transferencia no tiene categoría: salen las notas de transferencias.
    const transfers = (
      await suggest({ kind: 'transfer', categoryId: undefined })
    ).map((item) => item.note);
    expect(transfers).toContain('Pago de tarjeta');
    expect(transfers).not.toContain('Netflix');
    // Ingreso y gasto exigen categoría.
    await expect(
      service.noteSuggestions(
        alice,
        wa,
        Object.assign(new NoteSuggestionsQueryDto(), { kind: 'expense' }),
      ),
    ).rejects.toMatchObject({ status: 400 });
    // Una categoría ajena o sin notas devuelve una lista vacía, no un error.
    expect(await suggest({ categoryId: randomUUID() })).toEqual([]);
    // Quien solo puede leer el espacio también las ve; quien no es miembro
    // ni siquiera sabe que existe.
    expect((await suggest({}, bob)).map((item) => item.note)).toEqual(
      found.map((item) => item.note),
    );
    await expect(suggest({}, alice, wb)).rejects.toMatchObject({ status: 404 });
    // Una nota que se anula deja de sugerirse, y al restaurarla vuelve.
    const max = (
      await service.list(
        alice,
        wa,
        Object.assign(new MovementQueryDto(), { q: 'Max' }),
      )
    ).items.find((item) => item.note === 'Max')!;
    await service.cancel(alice, wa, max.id);
    expect((await suggest()).map((item) => item.note)).not.toContain('Max');
    await service.restore(alice, wa, max.id);
    expect((await suggest()).map((item) => item.note)).toContain('Max');
  });
});
