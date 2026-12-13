import { readFileSync, readdirSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
import type { PoolClient } from 'pg';
import type { DatabaseService } from '../database/database.service.js';
import { TransactionsService } from '../transactions/transactions.service.js';
import { InboxService, type PendingMovement } from './inbox.service.js';
import { PendingQueryDto } from './inbox.dto.js';

const purchase = (merchant: string, amount: string, time = '10:32:03') => ({
  from: 'BAC Credomatic <notificacion_hn@baccredomatic.com>',
  subject: 'BAC Credomatic Informa',
  receivedAt: '2026-12-13T16:32:09Z',
  text: `BAC Credomatic Informa:\n\nVISA 1234\n\nComercio\n\nMonto\n\n${merchant}\n\nL ${amount}\n\nHorario\n\n2026/12/13-${time}\n\nTipo de compra\n\nEstado\n\nTarjeta Presente\n\nAprobada`,
});

describe('bank notice inbox with real PostgreSQL semantics', () => {
  let db: PGlite, inbox: InboxService;
  const alice = randomUUID(),
    bob = randomUUID(),
    card = randomUUID(),
    food = randomUUID();
  let wa: string, wb: string;
  const withUser = async <T>(
    user: string,
    operation: (client: PoolClient) => Promise<T>,
  ): Promise<T> => {
    await db.exec('BEGIN');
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
  const pending = async (
    user = alice,
    ws = wa,
    status: 'pending' | 'discarded' = 'pending',
  ) => {
    const query = new PendingQueryDto();
    query.status = status;
    return (await inbox.list(user, ws, query)).items as PendingMovement[];
  };

  beforeAll(async () => {
    db = new PGlite();
    await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE SCHEMA auth;CREATE TABLE auth.users(id uuid PRIMARY KEY);
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA auth TO authenticated;GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;`);
    const dir = new URL('../../../../supabase/migrations/', import.meta.url);
    for (const file of readdirSync(dir)
      .filter((f) => f.endsWith('.sql'))
      .sort())
      await db.exec(readFileSync(new URL(file, dir), 'utf8'));
    await db.query('INSERT INTO auth.users VALUES($1),($2)', [alice, bob]);
    const members = (
      await db.query<{ user_id: string; workspace_id: string }>(
        'SELECT user_id,workspace_id FROM public.workspace_members',
      )
    ).rows;
    wa = members.find((row) => row.user_id === alice)!.workspace_id;
    wb = members.find((row) => row.user_id === bob)!.workspace_id;
    await db.query(
      `INSERT INTO public.accounts(id,workspace_id,name,currency) VALUES ($1,$2,'BAC','HNL')`,
      [card, wa],
    );
    await db.query(
      `INSERT INTO public.categories(id,workspace_id,name,kind) VALUES($1,$2,'Comida','expense')`,
      [food, wa],
    );
    const database = { withUser } as unknown as DatabaseService;
    inbox = new InboxService(database, new TransactionsService(database));
  }, 30000);
  afterAll(async () => {
    await db?.close();
  });

  it('stores notices only with a valid key, once, and only for its workspace', async () => {
    await expect(
      inbox.ingest(undefined, purchase('CAFE', '405')),
    ).rejects.toThrow('notice key is required');
    const { key, hint } = await inbox.createKey(alice, wa);
    expect(key).toMatch(/^pisto_nk_[A-Za-z0-9_-]{43}$/);
    expect(key.endsWith(hint)).toBe(true);
    const stored = await db.query<{ key_hash: string }>(
      'SELECT key_hash FROM public.notice_keys',
    );
    expect(stored.rows[0].key_hash).not.toContain(key);

    const auth = `Bearer ${key}`;
    expect(
      await inbox.ingest(auth, purchase('CAFE DEL PARQUE', '405')),
    ).toEqual({ status: 'added' });
    expect(
      await inbox.ingest(auth, purchase('CAFE DEL PARQUE', '405')),
    ).toEqual({ status: 'duplicate' });
    expect(
      await inbox.ingest(auth, {
        ...purchase('X', '1'),
        text: 'Inicio de sesión detectado',
      }),
    ).toEqual({ status: 'ignored', reason: 'not-a-movement' });
    await expect(
      inbox.ingest(`Bearer pisto_nk_${'A'.repeat(43)}`, purchase('CAFE', '9')),
    ).rejects.toThrow('not valid');

    const items = await pending();
    expect(items).toHaveLength(1);
    expect(items[0]).toMatchObject({
      provider: 'bac',
      kind: 'expense',
      amount_minor: '40500',
      description: 'Cafe Del Parque',
      instrument: '1234',
      suggested_account_id: null,
      duplicate: null,
    });
    expect(await pending(bob, wb)).toEqual([]);
    await expect(pending(bob, wa)).rejects.toThrow('Workspace not found');
    expect((await inbox.keys(bob, wb)).items).toEqual([]);
  });

  it('confirms into a movement with the same id, learns the card and flags duplicates', async () => {
    const [first] = await pending();
    const data = {
      kind: 'expense' as const,
      accountId: card,
      categoryId: food,
      amountMinor: first.amount_minor,
      occurredAt: new Date(first.occurred_at).toISOString(),
      note: 'Café del parque',
    };
    await expect(inbox.confirm(bob, wb, first.id, data)).rejects.toThrow(
      'not found',
    );
    const movement = await inbox.confirm(alice, wa, first.id, data);
    expect(movement.id).toBe(first.id);
    // Repetir con los mismos datos no duplica.
    expect((await inbox.confirm(alice, wa, first.id, data)).id).toBe(first.id);
    expect(await pending()).toEqual([]);

    const [{ key }] = [await inbox.createKey(alice, wa)];
    await inbox.ingest(
      `Bearer ${key}`,
      purchase('CAFE DEL PARQUE', '405', '11:00:00'),
    );
    const [second] = await pending();
    expect(second.suggested_account_id).toBe(card);
    expect(second.duplicate?.id).toBe(first.id);

    await inbox.setStatus(alice, wa, second.id, 'discarded');
    expect(await pending()).toEqual([]);
    expect((await pending(alice, wa, 'discarded')).map((p) => p.id)).toEqual([
      second.id,
    ]);
    await expect(inbox.confirm(alice, wa, second.id, data)).rejects.toThrow(
      'discarded',
    );
    await inbox.setStatus(alice, wa, second.id, 'pending');
    expect((await pending()).map((p) => p.id)).toEqual([second.id]);
    await expect(
      inbox.setStatus(alice, wa, first.id, 'discarded'),
    ).rejects.toThrow('already resolved');
  });

  it('revokes keys', async () => {
    const created = await inbox.createKey(alice, wa);
    await inbox.revokeKey(alice, wa, created.id);
    await expect(
      inbox.ingest(`Bearer ${created.key}`, purchase('Y', '7')),
    ).rejects.toThrow('not valid');
    await expect(inbox.revokeKey(bob, wb, created.id)).rejects.toThrow(
      'Not found',
    );
  });
});
