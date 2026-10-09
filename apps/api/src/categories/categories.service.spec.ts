import type { PoolClient } from 'pg';
import { CategoriesService } from './categories.service.js';
import type { DatabaseService } from '../database/database.service.js';

describe('CategoriesService', () => {
  const query = vi.fn();
  const client = { query } as unknown as PoolClient;
  const withUser = vi.fn(
    async (
      _user: string,
      operation: (client: PoolClient) => Promise<unknown>,
    ) => operation(client),
  );
  const service = new CategoriesService({
    withUser,
  } as unknown as DatabaseService);
  const data = {
    operationId: 'category-id',
    name: 'Food',
    kind: 'expense' as const,
    color: '#18864b',
    icon: 'utensils',
  };
  beforeEach(() => vi.resetAllMocks());

  it('parameterizes creation and uses the verified user context', async () => {
    query
      .mockResolvedValueOnce({ rows: [] })
      .mockResolvedValueOnce({ rows: [{ id: 'category-id' }] });
    expect(await service.create('verified-user', 'workspace', data)).toEqual({
      id: 'category-id',
    });
    expect(withUser).toHaveBeenCalledWith(
      'verified-user',
      expect.any(Function),
    );
    expect(query).toHaveBeenNthCalledWith(
      1,
      'SELECT private.create_category($1,$2,$3,$4,$5,$6)',
      ['workspace', 'category-id', 'Food', 'expense', '#18864b', 'utensils'],
    );
  });
  it('does not send a kind parameter on metadata updates', async () => {
    query.mockResolvedValueOnce({ rows: [] }).mockResolvedValueOnce({
      rows: [{ id: 'category-id', kind: 'expense' }],
    });
    await service.update('user', 'workspace', 'category-id', {
      name: 'Food',
      color: '#18864b',
      icon: 'utensils',
    });
    expect(query).toHaveBeenNthCalledWith(
      1,
      'SELECT private.update_category($1,$2,$3,$4,$5)',
      ['workspace', 'category-id', 'Food', '#18864b', 'utensils'],
    );
  });
  it('sanitizes denied writes and operation conflicts', async () => {
    query.mockRejectedValueOnce({ code: '42501', detail: 'private data' });
    await expect(
      service.create('user', 'workspace', data),
    ).rejects.toMatchObject({
      status: 403,
      message: 'Workspace write access denied',
    });
    query.mockRejectedValueOnce({ code: '23505' });
    await expect(
      service.create('user', 'workspace', data),
    ).rejects.toMatchObject({ status: 409 });
  });
  it('hides inaccessible workspaces', async () => {
    query.mockResolvedValueOnce({ rows: [] });
    await expect(service.list('user', 'other-workspace')).rejects.toMatchObject(
      { status: 404 },
    );
  });
});
