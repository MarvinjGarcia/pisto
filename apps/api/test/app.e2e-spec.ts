import { Test, TestingModule } from '@nestjs/testing';
import {
  FastifyAdapter,
  NestFastifyApplication,
} from '@nestjs/platform-fastify';
import { AppModule } from './../src/app.module.js';
import { AuthService } from '../src/auth/auth.service.js';
import { DatabaseService } from '../src/database/database.service.js';
import { UnauthorizedException, ValidationPipe } from '@nestjs/common';
import { AccountsService } from '../src/accounts/accounts.service.js';
import { CategoriesService } from '../src/categories/categories.service.js';

const accounts = { list: vi.fn(), create: vi.fn(), update: vi.fn() };
const categories = { list: vi.fn(), create: vi.fn(), update: vi.fn() };
const categoryData = {
  operationId: '00000000-0000-4000-8000-000000000030',
  name: 'Comida',
  kind: 'expense',
  color: '#18864b',
  icon: 'utensils',
};
const workspaceId = '00000000-0000-4000-8000-000000000010';
const accountId = '00000000-0000-4000-8000-000000000020';
const accountData = {
  operationId: accountId,
  name: 'Efectivo',
  kind: 'cash',
  currency: 'HNL',
  openingBalanceMinor: '12345',
  includeInTotal: true,
};

describe('AppController (e2e)', () => {
  let app: NestFastifyApplication;

  beforeEach(async () => {
    vi.clearAllMocks();
    categories.list.mockResolvedValue([]);
    categories.create.mockResolvedValue({
      ...categoryData,
      id: categoryData.operationId,
    });
    categories.update.mockResolvedValue({
      id: categoryData.operationId,
      name: 'Alimentación',
      kind: 'expense',
    });
    accounts.list.mockResolvedValue([]);
    accounts.create.mockResolvedValue({
      id: accountId,
      balance_minor: '12345',
    });
    accounts.update.mockResolvedValue({ id: accountId, name: 'Banco' });
    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    })
      .overrideProvider(AuthService)
      .useValue({
        verifyToken: vi.fn(async (token: string) => {
          if (token !== 'valid-test-token') throw new UnauthorizedException();
          return { id: '00000000-0000-0000-0000-000000000001' };
        }),
      })
      .overrideProvider(DatabaseService)
      .useValue({
        getIdentity: vi.fn(async () => ({ profile: null, workspaces: [] })),
      })
      .overrideProvider(AccountsService)
      .useValue(accounts)
      .overrideProvider(CategoriesService)
      .useValue(categories)
      .compile();

    app = moduleFixture.createNestApplication<NestFastifyApplication>(
      new FastifyAdapter(),
    );
    app.setGlobalPrefix('api/v1');
    app.enableCors({
      origin: 'http://localhost:5173',
      methods: ['GET', 'HEAD', 'POST', 'PATCH', 'OPTIONS'],
    });
    app.useGlobalPipes(
      new ValidationPipe({
        forbidNonWhitelisted: true,
        whitelist: true,
        transform: true,
      }),
    );
    await app.init();
    await app.getHttpAdapter().getInstance().ready();
  });

  it('/api/v1/health (GET)', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/api/v1/health',
    });

    expect(response.statusCode).toBe(200);
    expect(response.json()).toMatchObject({ status: 'ok' });
  });

  it('requires authentication on every category endpoint', async () => {
    for (const method of ['GET', 'POST', 'PATCH'] as const) {
      const response = await app.inject({
        method,
        url: `/api/v1/workspaces/${workspaceId}/categories${method === 'PATCH' ? `/${categoryData.operationId}` : ''}`,
      });
      expect(response.statusCode).toBe(401);
    }
    expect(categories.create).not.toHaveBeenCalled();
    expect(categories.update).not.toHaveBeenCalled();
  });

  it('lists and creates categories under the verified user identity', async () => {
    const headers = { authorization: 'Bearer valid-test-token' };
    const url = `/api/v1/workspaces/${workspaceId}/categories`;
    expect((await app.inject({ method: 'GET', url, headers })).statusCode).toBe(
      200,
    );
    const created = await app.inject({
      method: 'POST',
      url,
      headers,
      payload: { ...categoryData, name: ' Comida ' },
    });
    expect(created.statusCode).toBe(201);
    expect(categories.create).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({ name: 'Comida', kind: 'expense' }),
    );
  });

  it('rejects invalid category input, arbitrary icons and spoofed ownership', async () => {
    for (const payload of [
      { ...categoryData, name: '   ' },
      { ...categoryData, color: 'red' },
      { ...categoryData, icon: '<svg>' },
      { ...categoryData, kind: 'transfer' },
      { ...categoryData, userId: 'another-user' },
    ]) {
      const response = await app.inject({
        method: 'POST',
        url: `/api/v1/workspaces/${workspaceId}/categories`,
        headers: { authorization: 'Bearer valid-test-token' },
        payload,
      });
      expect(response.statusCode).toBe(400);
    }
    expect(categories.create).not.toHaveBeenCalled();
  });

  it('edits category metadata but rejects type changes', async () => {
    const request = {
      method: 'PATCH' as const,
      url: `/api/v1/workspaces/${workspaceId}/categories/${categoryData.operationId}`,
      headers: { authorization: 'Bearer valid-test-token' },
    };
    const changes = {
      name: 'Alimentación',
      color: '#abcdef',
      icon: 'utensils',
    };
    expect(
      (await app.inject({ ...request, payload: changes })).statusCode,
    ).toBe(200);
    expect(categories.update).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      categoryData.operationId,
      expect.objectContaining(changes),
    );
    expect(
      (
        await app.inject({
          ...request,
          payload: { ...changes, kind: 'income' },
        })
      ).statusCode,
    ).toBe(400);
    expect(categories.update).toHaveBeenCalledTimes(1);
  });

  afterEach(async () => {
    await app.close();
  });

  it('rejects missing and invalid sessions on /me', async () => {
    for (const headers of [{}, { authorization: 'Bearer invalid' }]) {
      const response = await app.inject({
        method: 'GET',
        url: '/api/v1/me',
        headers,
      });
      expect(response.statusCode).toBe(401);
    }
  });

  it('returns the verified identity, ignoring user IDs in query parameters', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/api/v1/me?userId=someone-else',
      headers: { authorization: 'Bearer valid-test-token' },
    });
    expect(response.statusCode).toBe(200);
    expect(response.json()).toEqual({
      user: { id: '00000000-0000-0000-0000-000000000001' },
      profile: null,
      workspaces: [],
    });
  });

  it('requires a verified session for every account operation', async () => {
    for (const method of ['GET', 'POST', 'PATCH'] as const) {
      const response = await app.inject({
        method,
        url: `/api/v1/workspaces/${workspaceId}/accounts${method === 'PATCH' ? `/${accountId}` : ''}`,
        ...(method === 'POST' ? { payload: accountData } : {}),
      });
      expect(response.statusCode).toBe(401);
    }
    expect(accounts.list).not.toHaveBeenCalled();
    expect(accounts.create).not.toHaveBeenCalled();
    expect(accounts.update).not.toHaveBeenCalled();
  });

  it('creates and lists accounts with the verified user identity', async () => {
    const headers = { authorization: 'Bearer valid-test-token' };
    const created = await app.inject({
      method: 'POST',
      url: `/api/v1/workspaces/${workspaceId}/accounts`,
      headers,
      payload: { ...accountData, name: ' Efectivo ' },
    });
    expect(created.statusCode).toBe(201);
    expect(accounts.create).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({
        name: 'Efectivo',
        openingBalanceMinor: '12345',
      }),
    );
    const listed = await app.inject({
      method: 'GET',
      url: `/api/v1/workspaces/${workspaceId}/accounts`,
      headers,
    });
    expect(listed.statusCode).toBe(200);
    expect(listed.json()).toEqual([]);
  });

  it('rejects invalid create payloads and client-supplied user IDs', async () => {
    for (const payload of [
      { ...accountData, openingBalanceMinor: 12.34 },
      { ...accountData, currency: 'JPY' },
      { ...accountData, name: '   ' },
      { ...accountData, createdBy: 'another-user' },
      { ...accountData, openingBalanceMinor: '12.34' },
    ]) {
      const response = await app.inject({
        method: 'POST',
        url: `/api/v1/workspaces/${workspaceId}/accounts`,
        headers: { authorization: 'Bearer valid-test-token' },
        payload,
      });
      expect(response.statusCode).toBe(400);
    }
    expect(accounts.create).not.toHaveBeenCalled();
  });

  it('allows metadata updates but rejects balance and currency changes', async () => {
    const changes = { name: 'Banco', kind: 'bank', includeInTotal: false };
    const request = {
      method: 'PATCH' as const,
      url: `/api/v1/workspaces/${workspaceId}/accounts/${accountId}`,
      headers: { authorization: 'Bearer valid-test-token' },
    };
    expect(
      (await app.inject({ ...request, payload: changes })).statusCode,
    ).toBe(200);
    expect(accounts.update).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      accountId,
      expect.objectContaining(changes),
    );
    for (const payload of [
      { ...changes, currency: 'USD' },
      { ...changes, openingBalanceMinor: '50000' },
    ]) {
      expect((await app.inject({ ...request, payload })).statusCode).toBe(400);
    }
    expect(accounts.update).toHaveBeenCalledTimes(1);
  });

  it('allows browser CORS preflight for authenticated account edits', async () => {
    const response = await app.inject({
      method: 'OPTIONS',
      url: `/api/v1/workspaces/${workspaceId}/accounts/${accountId}`,
      headers: {
        origin: 'http://localhost:5173',
        'access-control-request-method': 'PATCH',
        'access-control-request-headers': 'authorization,content-type',
      },
    });
    expect(response.statusCode).toBe(204);
    expect(response.headers['access-control-allow-methods']).toContain('PATCH');
    expect(response.headers['access-control-allow-origin']).toBe(
      'http://localhost:5173',
    );
  });
});
