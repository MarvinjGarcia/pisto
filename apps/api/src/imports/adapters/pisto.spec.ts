import { cardDesigns } from '../../accounts/card-designs.js';
import {
  parsePistoBackup,
  pistoCardDesigns,
  type PistoBackup,
} from './pisto.js';

function fixture(): PistoBackup {
  const account = '11111111-1111-4111-8111-111111111111';
  return {
    format: 'pisto',
    version: 1,
    exportedAt: '2026-10-11T12:00:00Z',
    workspace: { name: 'Synthetic', baseCurrency: 'HNL' },
    accounts: [
      {
        id: account,
        name: 'Cash',
        currency: 'HNL',
        kind: 'cash',
        includeInTotal: true,
        archivedAt: null,
        createdAt: '2026-10-01T12:00:00.123456Z',
        expectedMinor: '100',
      },
    ],
    categories: [
      {
        id: '22222222-2222-4222-8222-222222222222',
        name: 'Food',
        kind: 'expense',
        color: '#ABCDEF',
        icon: 'utensils',
        archivedAt: '2026-10-09T12:00:00Z',
      },
    ],
    movements: [
      {
        id: '33333333-3333-4333-8333-333333333333',
        kind: 'opening_balance',
        categoryId: null,
        occurredAt: '2026-10-01T12:00:00.123456Z',
        createdAt: '2026-10-01T12:00:00Z',
        deletedAt: null,
        note: 'Opening',
        entries: [{ accountId: account, currency: 'HNL', amountMinor: '100' }],
      },
      {
        id: '44444444-4444-4444-8444-444444444444',
        kind: 'expense',
        categoryId: '22222222-2222-4222-8222-222222222222',
        occurredAt: '2026-10-04T12:00:00Z',
        createdAt: '2026-10-04T12:00:00Z',
        deletedAt: '2026-10-09T12:00:00Z',
        note: 'Cancelled',
        entries: [{ accountId: account, currency: 'HNL', amountMinor: '-50' }],
      },
    ],
  };
}
const parse = (data: PistoBackup, user = 'alice') =>
  parsePistoBackup(Buffer.from(JSON.stringify(data)), user);
describe('native Pisto backup validation', () => {
  it('accepts exactly the card designs the API accepts', () => {
    expect([...pistoCardDesigns]).toEqual([...cardDesigns]);
  });
  it.each([
    'waves',
    'diagonal',
    'dots',
    'grid',
    'topo',
    'stripes',
    'mesh',
    'monogram',
  ])('preserves the %s wallet pattern and custom color', (design) => {
    const data = fixture();
    data.accounts[0]!.cardDesign = design;
    data.accounts[0]!.color = '#37a6d9';
    expect(parse(data).accounts[0]).toMatchObject({
      cardDesign: design,
      color: '#37a6d9',
    });
  });
  it('preserves microseconds, cancellations, archived categories and scopes IDs by user', () => {
    const data = fixture(),
      plan = parse(data);
    expect(plan.accounts[0]?.openingMinor).toBe('100');
    expect(plan.categories[0]?.archived).toBe(true);
    expect(plan.movements[0]?.occurredAt).toContain('.123456');
    expect(plan.movements[1]?.deletedAt).not.toBeNull();
    expect(plan.accounts[0]?.id).not.toBe(data.accounts[0]?.id);
    expect(parse(data, 'bob').accounts[0]?.id).not.toBe(plan.accounts[0]?.id);
    const reordered = structuredClone(data);
    reordered.exportedAt = '2026-10-12T12:00:00Z';
    reordered.movements.reverse();
    expect(parse(reordered).hash).toBe(plan.hash);
    expect(parse(reordered).accounts[0]?.id).toBe(plan.accounts[0]?.id);
  });
  it('supports an empty workspace and exact aggregate balances above JavaScript safe integers', () => {
    const data = fixture();
    data.accounts = [];
    data.movements = [];
    expect(parse(data).accounts).toHaveLength(0);
    const large = fixture();
    large.movements[1]!.deletedAt = null;
    large.movements[1]!.kind = 'income';
    large.movements[1]!.categoryId = null;
    for (const m of large.movements)
      m.entries[0]!.amountMinor = '9007199254740991';
    large.accounts[0]!.expectedMinor = '18014398509481982';
    expect(parse(large).accounts[0]?.expectedMinor).toBe('18014398509481982');
  });
  it('rejects inconsistent balances, malformed dates, identities, references, signs and unsupported versions', () => {
    const changes: ((d: PistoBackup) => void)[] = [
      (d) => {
        d.version = 2 as 1;
      },
      (d) => {
        d.accounts[0]!.expectedMinor = '101';
      },
      (d) => {
        d.accounts.push(d.accounts[0]!);
      },
      (d) => {
        d.movements[0]!.occurredAt = '2026-02-30T12:00:00Z';
      },
      (d) => {
        d.movements[0]!.entries[0]!.currency = 'USD';
      },
      (d) => {
        d.movements[1]!.entries[0]!.amountMinor = '50';
      },
      (d) => {
        d.movements[0]!.entries[0]!.amountMinor = 100 as unknown as string;
      },
      (d) => {
        d.movements[0]!.entries = [];
      },
      (d) => {
        d.movements[0]!.categoryId = d.categories[0]!.id;
      },
      (d) => {
        d.movements[1]!.categoryId = '55555555-5555-4555-8555-555555555555';
      },
    ];
    for (const change of changes) {
      const data = fixture();
      change(data);
      expect(() => parse(data)).toThrow();
    }
    expect(() => parsePistoBackup(Buffer.from('not JSON'), 'alice')).toThrow();
    expect(() =>
      parsePistoBackup(Buffer.alloc(8 * 1024 * 1024 + 1), 'alice'),
    ).toThrow();
  });
});
