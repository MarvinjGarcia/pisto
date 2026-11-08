import { McpService } from './mcp.service.js';

const owner = '00000000-0000-0000-0000-000000000001';
const workspace = '00000000-0000-0000-0000-000000000002';
const first = '00000000-0000-0000-0000-000000000003';
const second = '00000000-0000-0000-0000-000000000004';

describe('McpService', () => {
  const identity = { getIdentity: vi.fn() };
  const accounts = { list: vi.fn() };
  const transactions = { list: vi.fn() };
  const statistics = { report: vi.fn() };
  const service = new McpService(
    identity as never,
    accounts as never,
    transactions as never,
    statistics as never,
  );

  beforeEach(() => vi.clearAllMocks());

  it('lists only the verified user workspaces', async () => {
    identity.getIdentity.mockResolvedValue({
      workspaces: [{ id: workspace, name: 'Personal' }],
    });
    expect(await service.call(owner, 'list_workspaces', {})).toEqual({
      workspaces: [{ id: workspace, name: 'Personal' }],
    });
    expect(identity.getIdentity).toHaveBeenCalledWith(owner);
  });

  it('sums only included accounts by currency, or the selected account', async () => {
    accounts.list.mockResolvedValue([
      {
        id: first,
        name: 'Banco',
        currency: 'HNL',
        kind: 'bank',
        include_in_total: true,
        balance_minor: '1234',
        archived_at: null,
      },
      {
        id: second,
        name: 'Separada',
        currency: 'HNL',
        kind: 'cash',
        include_in_total: false,
        balance_minor: '500',
        archived_at: null,
      },
    ]);
    const all = (await service.call(owner, 'get_balances', {
      workspace_id: workspace,
    })) as { totals: unknown[] };
    expect(all.totals).toEqual([{ currency: 'HNL', balance_minor: '1234' }]);
    const selected = (await service.call(owner, 'get_balances', {
      workspace_id: workspace,
      account_id: second,
    })) as { totals: unknown[] };
    expect(selected.totals).toEqual([
      { currency: 'HNL', balance_minor: '500' },
    ]);
    expect(accounts.list).toHaveBeenCalledWith(owner, workspace, 'all');
  });

  it('bounds movement results and rejects unknown arguments', async () => {
    transactions.list.mockResolvedValue({ items: [], total: 0 });
    await service.call(owner, 'list_movements', { workspace_id: workspace });
    expect(transactions.list).toHaveBeenCalledWith(owner, workspace, {
      accountId: undefined,
      from: undefined,
      to: undefined,
      limit: 25,
      offset: 0,
      includeCancelled: false,
    });
    await expect(
      service.call(owner, 'list_movements', {
        workspace_id: workspace,
        limit: 51,
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      service.call(owner, 'list_movements', {
        workspace_id: workspace,
        arbitrary: true,
      }),
    ).rejects.toMatchObject({ status: 400 });
  });

  it('limits spending summary period and omits detailed series', async () => {
    statistics.report.mockResolvedValue({
      timezone: 'America/Tegucigalpa',
      totals: [],
      categories: [],
      series: [{ private: true }],
    });
    const summary = await service.call(owner, 'get_spending_summary', {
      workspace_id: workspace,
      from: '2026-11-01',
      to: '2026-11-08',
    });
    expect(summary).not.toHaveProperty('series');
    await expect(
      service.call(owner, 'get_spending_summary', {
        workspace_id: workspace,
        from: '2020-01-01',
        to: '2026-11-08',
      }),
    ).rejects.toMatchObject({ status: 400 });
  });
});
