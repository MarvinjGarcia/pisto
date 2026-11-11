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
import { TransactionsService } from '../src/transactions/transactions.service.js';
import { ImportsService } from '../src/imports/imports.service.js';
import { StatisticsService } from '../src/statistics/statistics.service.js';
import { SettingsService } from '../src/settings/settings.service.js';
const statistics = {
  report: vi.fn(),
  balanceSeries: vi.fn(),
  categoryNotes: vi.fn(),
};
const settings = { updateProfile: vi.fn(), updateWorkspace: vi.fn() };
const imports = { preview: vi.fn(), confirm: vi.fn() };

const accounts = {
  list: vi.fn(),
  create: vi.fn(),
  update: vi.fn(),
  setArchived: vi.fn(),
};
const categories = {
  list: vi.fn(),
  create: vi.fn(),
  update: vi.fn(),
  setArchived: vi.fn(),
};
const transactions = {
  list: vi.fn(),
  noteSuggestions: vi.fn(),
  create: vi.fn(),
  update: vi.fn(),
  cancel: vi.fn(),
  restore: vi.fn(),
  revisions: vi.fn(),
};
const movementData = {
  operationId: '00000000-0000-4000-8000-000000000050',
  kind: 'expense',
  accountId: '00000000-0000-4000-8000-000000000020',
  categoryId: '00000000-0000-4000-8000-000000000030',
  amountMinor: '1250',
  occurredAt: '2026-10-09T12:00:00-06:00',
  note: 'Lunch',
};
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
  it('validates granularity, comparison and the balance series route', async () => {
    const headers = { authorization: 'Bearer valid-test-token' };
    const base = `/api/v1/workspaces/${workspaceId}`;
    const range = 'from=2026-10-01&to=2026-10-31';
    const get = (path: string, withAuth = true) =>
      app.inject({
        method: 'GET',
        url: base + path,
        headers: withAuth ? headers : {},
      });
    expect((await get(`/balance-series?${range}`, false)).statusCode).toBe(401);
    for (const bad of [
      `/statistics?${range}&granularity=year`,
      `/statistics?${range}&compare=next`,
      `/statistics?${range}&compare=`,
      `/statistics?${range}&unknown=1`,
      `/balance-series`,
      `/balance-series?from=2026-10-01`,
      `/balance-series?${range}&granularity=hour`,
      `/balance-series?${range}&accountId=nope`,
      `/balance-series?${range}&currency=usd`,
      `/balance-series?${range}&compare=previous`,
    ]) {
      expect((await get(bad)).statusCode, bad).toBe(400);
    }
    statistics.report.mockResolvedValue({ totals: [] });
    statistics.balanceSeries.mockResolvedValue({ series: [] });
    expect(
      (await get(`/statistics?${range}&granularity=week&compare=previous`))
        .statusCode,
    ).toBe(200);
    expect(statistics.report).toHaveBeenLastCalledWith(
      expect.any(String),
      workspaceId,
      expect.objectContaining({ granularity: 'week', compare: 'previous' }),
    );
    expect(
      (
        await get(
          `/balance-series?${range}&granularity=month&accountId=${accountId}&currency=HNL`,
        )
      ).statusCode,
    ).toBe(200);
    expect(statistics.balanceSeries).toHaveBeenLastCalledWith(
      expect.any(String),
      workspaceId,
      expect.objectContaining({
        granularity: 'month',
        accountId,
        currency: 'HNL',
      }),
    );
  });

  it('serves the notes of a category with safe defaults and rejects malformed filters', async () => {
    const headers = { authorization: 'Bearer valid-test-token' };
    const base = `/api/v1/workspaces/${workspaceId}/statistics/category-notes`;
    const category = '00000000-0000-4000-8000-000000000070';
    const valid = `from=2026-10-01&to=2026-10-31&kind=expense&categoryId=${category}&currency=HNL`;
    const get = (query: string, withAuth = true) =>
      app.inject({
        method: 'GET',
        url: `${base}?${query}`,
        headers: withAuth ? headers : {},
      });
    expect((await get(valid, false)).statusCode).toBe(401);
    for (const bad of [
      '',
      'from=2026-10-01&to=2026-10-31',
      `from=2026-10-01&to=invalid&kind=expense&categoryId=${category}&currency=HNL`,
      `from=2026-10-01&to=2026-10-31&kind=transfer&categoryId=${category}&currency=HNL`,
      `from=2026-10-01&to=2026-10-31&kind=expense&categoryId=nope&currency=HNL`,
      // La moneda es obligatoria y en mayúsculas: no se mezclan monedas.
      `from=2026-10-01&to=2026-10-31&kind=expense&categoryId=${category}`,
      `from=2026-10-01&to=2026-10-31&kind=expense&categoryId=${category}&currency=hnl`,
      `${valid}&accountId=nope`,
      `${valid}&limit=0`,
      `${valid}&limit=21`,
      `${valid}&limit=abc`,
      `${valid}&unknown=1`,
    ]) {
      expect((await get(bad)).statusCode, bad).toBe(400);
    }
    expect(statistics.categoryNotes).not.toHaveBeenCalled();
    statistics.categoryNotes.mockResolvedValue({
      items: [{ note: 'Netflix', amount: '14900', count: 2 }],
    });
    const response = await get(valid);
    expect(response.statusCode).toBe(200);
    expect(response.json()).toEqual({
      items: [{ note: 'Netflix', amount: '14900', count: 2 }],
    });
    // La identidad sale del token; el límite por omisión es 8.
    expect(statistics.categoryNotes).toHaveBeenLastCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({
        kind: 'expense',
        categoryId: category,
        currency: 'HNL',
        limit: 8,
      }),
    );
    expect(
      (await get(`${valid}&accountId=${accountId}&limit=5`)).statusCode,
    ).toBe(200);
    expect(statistics.categoryNotes).toHaveBeenLastCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({ accountId, limit: 5 }),
    );
    expect(statistics.categoryNotes).toHaveBeenCalledTimes(2);
  });

  it('authenticates and validates statistics and settings routes', async () => {
    const url = `/api/v1/workspaces/${workspaceId}/statistics`;
    const headers = { authorization: 'Bearer valid-test-token' };
    expect((await app.inject({ method: 'GET', url })).statusCode).toBe(401);
    for (const query of [
      '',
      '?from=2026-10-01&to=invalid',
      '?from=2026-10-01&to=2026-10-31&accountId=invalid',
      '?from=2026-10-01&to=2026-10-31&currency=usd',
    ]) {
      expect(
        (await app.inject({ method: 'GET', url: url + query, headers }))
          .statusCode,
      ).toBe(400);
    }
    statistics.report.mockResolvedValue({ totals: [] });
    expect(
      (
        await app.inject({
          method: 'GET',
          url: url + '?from=2026-10-01&to=2026-10-31',
          headers,
        })
      ).statusCode,
    ).toBe(200);
    expect(
      (
        await app.inject({
          method: 'PATCH',
          url: '/api/v1/me/settings',
          headers,
          payload: { displayName: 'Test', timezone: 'UTC', userId: accountId },
        })
      ).statusCode,
    ).toBe(400);
    settings.updateProfile.mockResolvedValue({
      display_name: 'Test',
      timezone: 'UTC',
    });
    expect(
      (
        await app.inject({
          method: 'PATCH',
          url: '/api/v1/me/settings',
          headers,
          payload: { displayName: 'Test', timezone: 'UTC' },
        })
      ).statusCode,
    ).toBe(200);
    const workspaceUrl = `/api/v1/workspaces/${workspaceId}/settings`;
    expect(
      (
        await app.inject({
          method: 'PATCH',
          url: workspaceUrl,
          headers,
          payload: { name: 'Test', baseCurrency: 'usd' },
        })
      ).statusCode,
    ).toBe(400);
    settings.updateWorkspace.mockResolvedValue({
      name: 'Test',
      base_currency: 'USD',
    });
    expect(
      (
        await app.inject({
          method: 'PATCH',
          url: workspaceUrl,
          headers,
          payload: { name: 'Test', baseCurrency: 'USD' },
        })
      ).statusCode,
    ).toBe(200);
  });
  it('requires authentication, validated backup parameters and explicit import confirmation', async () => {
    const url = `/api/v1/workspaces/${workspaceId}/imports`,
      headers = { authorization: 'Bearer valid-test-token' };
    expect(
      (await app.inject({ method: 'POST', url: `${url}/preview`, payload: {} }))
        .statusCode,
    ).toBe(401);
    for (const payload of [
      { backupBase64: 'a'.repeat(44), dateOffset: 'invalid' },
      { backupBase64: 'short', dateOffset: '-06:00' },
      { backupBase64: 'a'.repeat(44), dateOffset: '-06:00', userId: accountId },
    ])
      expect(
        (
          await app.inject({
            method: 'POST',
            url: `${url}/preview`,
            headers,
            payload,
          })
        ).statusCode,
      ).toBe(400);
    imports.preview.mockResolvedValue({ previewId: accountId });
    expect(
      (
        await app.inject({
          method: 'POST',
          url: `${url}/preview`,
          headers,
          payload: { backupBase64: 'a'.repeat(44), dateOffset: '-06:00' },
        })
      ).statusCode,
    ).toBe(201);
    expect(imports.preview).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      { backupBase64: 'a'.repeat(44), dateOffset: '-06:00' },
    );
    expect(
      (
        await app.inject({
          method: 'POST',
          url: `${url}/confirm`,
          headers,
          payload: {
            previewId: accountId,
            name: 'Respaldo personal',
            confirm: false,
          },
        })
      ).statusCode,
    ).toBe(400);
    expect(imports.confirm).not.toHaveBeenCalled();
    imports.confirm.mockResolvedValue({ workspaceId: accountId });
    expect(
      (
        await app.inject({
          method: 'POST',
          url: `${url}/confirm`,
          headers,
          payload: {
            previewId: accountId,
            name: 'Respaldo personal',
            confirm: true,
          },
        })
      ).statusCode,
    ).toBe(201);
  });
  it('validates archive requests and status filters for both resources', async () => {
    for (const [resource, id, mock] of [
      ['accounts', accountId, accounts],
      ['categories', categoryData.operationId, categories],
    ] as const) {
      mock.setArchived.mockResolvedValue({
        id,
        archived_at: '2026-10-09T12:00:00Z',
      });
      const url = `/api/v1/workspaces/${workspaceId}/${resource}/${id}/archive`;
      expect(
        (
          await app.inject({
            method: 'PATCH',
            url,
            payload: { archived: true },
          })
        ).statusCode,
      ).toBe(401);
      const headers = { authorization: 'Bearer valid-test-token' };
      for (const payload of [
        { archived: 'true' },
        {},
        { archived: true, userId: accountId },
      ]) {
        expect(
          (await app.inject({ method: 'PATCH', url, headers, payload }))
            .statusCode,
        ).toBe(400);
      }
      expect(
        (
          await app.inject({
            method: 'PATCH',
            url,
            headers,
            payload: { archived: true },
          })
        ).statusCode,
      ).toBe(200);
      expect(mock.setArchived).toHaveBeenCalledWith(
        '00000000-0000-0000-0000-000000000001',
        workspaceId,
        id,
        true,
      );
      expect(
        (
          await app.inject({
            method: 'GET',
            url: `/api/v1/workspaces/${workspaceId}/${resource}?status=invalid`,
            headers,
          })
        ).statusCode,
      ).toBe(400);
      expect(
        (
          await app.inject({
            method: 'GET',
            url: `/api/v1/workspaces/${workspaceId}/${resource}?status=archived`,
            headers,
          })
        ).statusCode,
      ).toBe(200);
      expect(mock.list).toHaveBeenLastCalledWith(
        '00000000-0000-0000-0000-000000000001',
        workspaceId,
        'archived',
      );
    }
  });

  beforeEach(async () => {
    vi.clearAllMocks();
    transactions.list.mockResolvedValue({
      items: [],
      total: 0,
      summary: [],
      limit: 25,
      offset: 0,
    });
    transactions.noteSuggestions.mockResolvedValue({ items: [] });
    transactions.create.mockResolvedValue({ id: movementData.operationId });
    transactions.update.mockResolvedValue({ id: movementData.operationId });
    transactions.cancel.mockResolvedValue({
      id: movementData.operationId,
      deleted_at: '2026-10-09T18:00:00Z',
    });
    transactions.restore.mockResolvedValue({
      id: movementData.operationId,
      deleted_at: null,
    });
    transactions.revisions.mockResolvedValue([]);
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
      .overrideProvider(StatisticsService)
      .useValue(statistics)
      .overrideProvider(SettingsService)
      .useValue(settings)
      .overrideProvider(ImportsService)
      .useValue(imports)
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
      .overrideProvider(TransactionsService)
      .useValue(transactions)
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

  it('requires authentication for creation, history, edits, cancellation and audit', async () => {
    for (const [method, suffix] of [
      ['GET', ''],
      ['GET', '/note-suggestions?kind=transfer'],
      ['POST', ''],
      ['PATCH', `/${movementData.operationId}`],
      ['POST', `/${movementData.operationId}/cancel`],
      ['POST', `/${movementData.operationId}/restore`],
      ['GET', `/${movementData.operationId}/revisions`],
    ] as const) {
      expect(
        (
          await app.inject({
            method,
            url: `/api/v1/workspaces/${workspaceId}/transactions${suffix}`,
          })
        ).statusCode,
      ).toBe(401);
    }
    expect(transactions.create).not.toHaveBeenCalled();
    expect(transactions.cancel).not.toHaveBeenCalled();
    expect(transactions.restore).not.toHaveBeenCalled();
    expect(transactions.noteSuggestions).not.toHaveBeenCalled();
  });
  it('serves note suggestions with safe defaults and rejects malformed filters', async () => {
    const headers = { authorization: 'Bearer valid-test-token' },
      url = `/api/v1/workspaces/${workspaceId}/transactions/note-suggestions`,
      category = '00000000-0000-4000-8000-000000000060';
    transactions.noteSuggestions.mockResolvedValue({
      items: [
        { note: 'Netflix', uses: 3, last_used_at: '2026-10-10T18:00:00Z' },
      ],
    });
    const response = await app.inject({
      method: 'GET',
      url: `${url}?kind=expense&categoryId=${category}`,
      headers,
    });
    expect(response.statusCode).toBe(200);
    expect(response.json()).toEqual({
      items: [
        { note: 'Netflix', uses: 3, last_used_at: '2026-10-10T18:00:00Z' },
      ],
    });
    // La identidad sale del token y el límite por omisión es 6.
    expect(transactions.noteSuggestions).toHaveBeenLastCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({
        kind: 'expense',
        categoryId: category,
        limit: 6,
      }),
    );
    // Una transferencia no lleva categoría; el límite llega como número.
    expect(
      (
        await app.inject({
          method: 'GET',
          url: `${url}?kind=transfer&limit=3`,
          headers,
        })
      ).statusCode,
    ).toBe(200);
    expect(transactions.noteSuggestions).toHaveBeenLastCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({ kind: 'transfer', limit: 3 }),
    );
    expect(transactions.noteSuggestions).toHaveBeenCalledTimes(2);
    // Sin tipo, tipo desconocido, categoría que no es UUID, y límites absurdos.
    for (const query of [
      '',
      'kind=opening_balance',
      'kind=expense&categoryId=not-a-uuid',
      `kind=expense&categoryId=${category}&limit=0`,
      `kind=expense&categoryId=${category}&limit=21`,
      `kind=expense&categoryId=${category}&limit=abc`,
    ]) {
      expect(
        (await app.inject({ method: 'GET', url: `${url}?${query}`, headers }))
          .statusCode,
        query,
      ).toBe(400);
    }
    expect(
      (
        await app.inject({
          method: 'GET',
          url: `/api/v1/workspaces/not-a-uuid/transactions/note-suggestions?kind=transfer`,
          headers,
        })
      ).statusCode,
    ).toBe(400);
    expect(transactions.noteSuggestions).toHaveBeenCalledTimes(2);
  });
  it('creates, edits and cancels movements with a verified identity', async () => {
    const headers = { authorization: 'Bearer valid-test-token' },
      url = `/api/v1/workspaces/${workspaceId}/transactions`;
    expect(
      (
        await app.inject({
          method: 'POST',
          url,
          headers,
          payload: movementData,
        })
      ).statusCode,
    ).toBe(201);
    expect(transactions.create).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({ amountMinor: '1250' }),
    );
    const { operationId: _id, ...changes } = movementData;
    expect(
      (
        await app.inject({
          method: 'PATCH',
          url: `${url}/${movementData.operationId}`,
          headers,
          payload: changes,
        })
      ).statusCode,
    ).toBe(200);
    expect(
      (
        await app.inject({
          method: 'POST',
          url: `${url}/${movementData.operationId}/cancel`,
          headers,
        })
      ).statusCode,
    ).toBe(201);
    expect(transactions.cancel).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      movementData.operationId,
    );
    expect(
      (
        await app.inject({
          method: 'POST',
          url: `${url}/${movementData.operationId}/restore`,
          headers,
        })
      ).statusCode,
    ).toBe(201);
    expect(transactions.restore).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      movementData.operationId,
    );
    // Un identificador que no es UUID no llega al servicio.
    expect(
      (
        await app.inject({
          method: 'POST',
          url: `${url}/not-a-uuid/restore`,
          headers,
        })
      ).statusCode,
    ).toBe(400);
  });
  it('passes a trimmed search text and rejects an oversized one', async () => {
    const headers = { authorization: 'Bearer valid-test-token' },
      url = `/api/v1/workspaces/${workspaceId}/transactions`;
    expect(
      (
        await app.inject({
          method: 'GET',
          url: `${url}?q=%20Pe%C3%B1a%20`,
          headers,
        })
      ).statusCode,
    ).toBe(200);
    expect(transactions.list).toHaveBeenLastCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({ q: 'Peña' }),
    );
    expect(
      (
        await app.inject({
          method: 'GET',
          url: `${url}?q=${'x'.repeat(101)}`,
          headers,
        })
      ).statusCode,
    ).toBe(400);
  });
  it('validates money, timestamps, kinds and client-supplied identity', async () => {
    for (const payload of [
      { ...movementData, amountMinor: 12.5 },
      { ...movementData, amountMinor: '0' },
      { ...movementData, amountMinor: '-5' },
      { ...movementData, amountMinor: '1.25' },
      { ...movementData, kind: 'opening_balance' },
      { ...movementData, occurredAt: '2026-10-09' },
      { ...movementData, occurredAt: '2026-02-30T12:00:00Z' },
      { ...movementData, createdBy: accountId },
      { ...movementData, note: 'x'.repeat(1001) },
    ]) {
      expect(
        (
          await app.inject({
            method: 'POST',
            url: `/api/v1/workspaces/${workspaceId}/transactions`,
            headers: { authorization: 'Bearer valid-test-token' },
            payload,
          })
        ).statusCode,
      ).toBe(400);
    }
    expect(transactions.create).not.toHaveBeenCalled();
  });
  it('parses safe pagination and rejects malformed history filters', async () => {
    const headers = { authorization: 'Bearer valid-test-token' },
      url = `/api/v1/workspaces/${workspaceId}/transactions`;
    expect(
      (
        await app.inject({
          method: 'GET',
          url: `${url}?limit=10&offset=20&includeCancelled=true&kind=expense`,
          headers,
        })
      ).statusCode,
    ).toBe(200);
    expect(transactions.list).toHaveBeenCalledWith(
      '00000000-0000-0000-0000-000000000001',
      workspaceId,
      expect.objectContaining({
        limit: 10,
        offset: 20,
        includeCancelled: true,
        kind: 'expense',
      }),
    );
    for (const query of [
      'limit=101',
      'offset=-1',
      'includeCancelled=yes',
      'accountId=invalid',
      'from=invalid',
      'kind=invalid',
    ]) {
      expect(
        (await app.inject({ method: 'GET', url: `${url}?${query}`, headers }))
          .statusCode,
      ).toBe(400);
    }
    expect(transactions.list).toHaveBeenCalledTimes(1);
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
