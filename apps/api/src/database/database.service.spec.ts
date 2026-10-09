import { ConfigService } from '@nestjs/config';
import { ServiceUnavailableException } from '@nestjs/common';
import { vi } from 'vitest';
import { DatabaseService } from './database.service.js';

const { query, end, connect, release } = vi.hoisted(() => ({
  query: vi.fn(),
  end: vi.fn(),
  connect: vi.fn(),
  release: vi.fn(),
}));
vi.mock('pg', () => ({
  Pool: class {
    query = query;
    end = end;
    connect = connect;
    on = vi.fn();
  },
}));

describe('DatabaseService', () => {
  beforeEach(() => vi.clearAllMocks());

  it('uses transaction-local user claims and drops administrative privileges', async () => {
    const id = '00000000-0000-0000-0000-000000000001';
    connect.mockResolvedValue({ query, release });
    query.mockResolvedValue({ rows: [] });
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(service.getIdentity(id)).resolves.toEqual({
      profile: null,
      workspaces: [],
    });
    expect(query).toHaveBeenNthCalledWith(1, 'BEGIN');
    expect(query).toHaveBeenNthCalledWith(2, 'SET LOCAL ROLE authenticated');
    expect(query).toHaveBeenNthCalledWith(
      3,
      "SELECT set_config('request.jwt.claim.sub', $1, true)",
      [id],
    );
    expect(query).toHaveBeenLastCalledWith('COMMIT');
    expect(release).toHaveBeenCalledOnce();
  });

  it('rolls back and releases the client when an identity query fails', async () => {
    connect.mockResolvedValue({ query, release });
    query.mockResolvedValue({ rows: [] });
    query.mockRejectedValueOnce(new Error('private error'));
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(service.getIdentity('id')).rejects.toThrow(
      'Database operation is unavailable',
    );
    expect(query).toHaveBeenLastCalledWith('ROLLBACK');
    expect(release).toHaveBeenCalledOnce();
  });

  it('reports PostgreSQL availability only after a query succeeds', async () => {
    query.mockResolvedValueOnce({ rows: [] });
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(service.checkConnection()).resolves.toEqual({
      status: 'ok',
      database: 'connected',
    });
    expect(query).toHaveBeenCalledWith('SELECT 1');
    await service.onApplicationShutdown();
    expect(end).toHaveBeenCalled();
  });

  it('hides database error details when PostgreSQL is unavailable', async () => {
    query.mockRejectedValueOnce(new Error('private database error'));
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(service.checkConnection()).rejects.toThrow(
      'Database is unavailable',
    );
  });

  it('returns unavailable if the connection has not been configured', async () => {
    const service = new DatabaseService(new ConfigService());
    await expect(service.checkConnection()).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    expect(query).not.toHaveBeenCalled();
  });
});
