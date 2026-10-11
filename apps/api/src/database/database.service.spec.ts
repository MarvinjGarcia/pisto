import { ConfigService } from '@nestjs/config';
import { Logger, ServiceUnavailableException } from '@nestjs/common';
import { vi } from 'vitest';
import { DatabaseService } from './database.service.js';

const { query, end, connect, release, poolOptions } = vi.hoisted(() => ({
  query: vi.fn(),
  end: vi.fn(),
  connect: vi.fn(),
  release: vi.fn(),
  poolOptions: vi.fn(),
}));
vi.mock('pg', () => ({
  Pool: class {
    constructor(options: unknown) {
      poolOptions(options);
    }
    query = query;
    end = end;
    connect = connect;
    on = vi.fn();
  },
}));

describe('DatabaseService', () => {
  beforeEach(() => vi.clearAllMocks());

  it('allows bounded hosted connection startup and retains certificate verification', () => {
    new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    expect(poolOptions).toHaveBeenCalledWith(
      expect.objectContaining({
        connectionTimeoutMillis: 15000,
        keepAlive: true,
        max: 5,
        statement_timeout: 10000,
        idle_in_transaction_session_timeout: 15000,
        ssl: { rejectUnauthorized: true },
      }),
    );
  });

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

  it('cancels slow operations, rolls back and safely returns the connection', async () => {
    const warning = vi
      .spyOn(Logger.prototype, 'warn')
      .mockImplementation(() => {});
    connect.mockResolvedValue({ query, release });
    query.mockResolvedValue({ rows: [] });
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(
      service.withUser('user', async () => {
        throw Object.assign(new Error('private SQL'), { code: '57014' });
      }),
    ).rejects.toThrow('Database operation is unavailable');
    expect(query).toHaveBeenLastCalledWith('ROLLBACK');
    expect(release).toHaveBeenCalledWith(false);
    expect(warning).toHaveBeenCalledWith(
      'PostgreSQL operation cancelled: STATEMENT_TIMEOUT',
    );
    warning.mockRestore();
  });

  it('discards a connection if rollback fails instead of leaking transaction state', async () => {
    connect.mockResolvedValue({ query, release });
    query.mockResolvedValue({ rows: [] });
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(
      service.withUser('user', async () => {
        query.mockRejectedValueOnce(new Error('connection lost'));
        throw new Error('operation failed');
      }),
    ).rejects.toThrow('Database operation is unavailable');
    expect(release).toHaveBeenCalledWith(true);
  });

  it('hides database error details when PostgreSQL is unavailable', async () => {
    const warning = vi
      .spyOn(Logger.prototype, 'warn')
      .mockImplementation(() => {});
    query.mockRejectedValueOnce(new Error('private database error'));
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    await expect(service.checkConnection()).rejects.toThrow(
      'Database is unavailable',
    );
    expect(warning).toHaveBeenCalledWith(
      'PostgreSQL connection failed: CONNECTION_FAILED',
    );
    warning.mockRestore();
  });

  it('logs only a safe connection error code, never raw credentials or SQL', async () => {
    const warning = vi
      .spyOn(Logger.prototype, 'warn')
      .mockImplementation(() => {});
    const service = new DatabaseService(
      new ConfigService({ DATABASE_URL: 'postgresql://example' }),
    );
    query.mockRejectedValueOnce(
      Object.assign(new Error('private connection string and SQL'), {
        code: 'ENETUNREACH',
      }),
    );
    await expect(service.checkConnection()).rejects.toThrow(
      'Database is unavailable',
    );
    expect(warning).toHaveBeenCalledWith(
      'PostgreSQL connection failed: ENETUNREACH',
    );
    warning.mockRestore();
  });

  it('returns unavailable if the connection has not been configured', async () => {
    const service = new DatabaseService(new ConfigService());
    await expect(service.checkConnection()).rejects.toBeInstanceOf(
      ServiceUnavailableException,
    );
    expect(query).not.toHaveBeenCalled();
  });
});
