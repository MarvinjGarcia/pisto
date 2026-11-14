import type { PoolClient } from 'pg';
import { AccountsService } from './accounts.service.js';
import { DatabaseService } from '../database/database.service.js';
import type { CreateAccountDto } from './accounts.dto.js';

describe('AccountsService', () => {
  const query = vi.fn();
  const client = { query } as unknown as PoolClient;
  const withUser = vi.fn(
    async (_user: string, action: (client: PoolClient) => Promise<unknown>) =>
      action(client),
  );
  const service = new AccountsService({
    withUser,
  } as unknown as DatabaseService);
  const data = {
    name: 'Cash',
    kind: 'cash',
    currency: 'HNL',
    openingBalanceMinor: '12345',
    operationId: 'operation-id',
    includeInTotal: true,
  } satisfies CreateAccountDto;
  beforeEach(() => vi.resetAllMocks());
  it('rejects balances outside the exact range before accessing the database', async () => {
    await expect(
      service.create('user', 'workspace', {
        ...data,
        openingBalanceMinor: '9007199254740992',
      }),
    ).rejects.toMatchObject({ status: 400 });
    expect(withUser).not.toHaveBeenCalled();
  });
  it('calls the scoped function with parameterized data and the verified user', async () => {
    query.mockResolvedValueOnce({ rows: [] }).mockResolvedValueOnce({
      rows: [{ id: 'operation-id', balance_minor: '12345' }],
    });
    expect(
      await service.create('verified-user', 'workspace', data),
    ).toMatchObject({ id: 'operation-id' });
    expect(withUser).toHaveBeenCalledWith(
      'verified-user',
      expect.any(Function),
    );
    expect(query).toHaveBeenNthCalledWith(
      1,
      'SELECT private.create_account($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [
        'workspace',
        'operation-id',
        'Cash',
        'cash',
        'HNL',
        '12345',
        true,
        null,
        null,
      ],
    );
  });
  it('maps denied workspace writes to 403 without leaking SQL error details', async () => {
    query.mockRejectedValueOnce({ code: '42501', detail: 'private details' });
    await expect(
      service.create('user', 'workspace', data),
    ).rejects.toMatchObject({
      status: 403,
      message: 'Workspace write access denied',
    });
  });
  it('returns 404 for workspaces hidden by RLS', async () => {
    query.mockResolvedValueOnce({ rows: [] });
    await expect(
      service.list('user', 'another-workspace'),
    ).rejects.toMatchObject({ status: 404 });
  });
  it('creates a styled card through the idempotent design function', async () => {
    query.mockResolvedValueOnce({ rows: [] }).mockResolvedValueOnce({
      rows: [{ id: 'operation-id', card_design: 'rings' }],
    });
    await expect(
      service.create('user', 'workspace', { ...data, cardDesign: 'rings' }),
    ).resolves.toMatchObject({ card_design: 'rings' });
    expect(query).toHaveBeenNthCalledWith(
      1,
      'SELECT private.create_account_with_design($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',
      [
        'workspace',
        'operation-id',
        'Cash',
        'cash',
        'HNL',
        '12345',
        true,
        null,
        null,
        'rings',
      ],
    );
  });
});
