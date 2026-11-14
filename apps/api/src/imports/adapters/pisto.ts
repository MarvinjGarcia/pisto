import { createHash } from 'node:crypto';

// Este adaptador corre en un hilo aparte que lo carga tal cual (sin
// empaquetar): no puede importar otros módulos del proyecto. Esta lista repite
// la de accounts/card-designs.ts; una prueba comprueba que coincidan.
export const pistoCardDesigns = [
  'plain',
  'gradient',
  'rings',
  'waves',
  'diagonal',
  'dots',
  'grid',
  'topo',
  'stripes',
  'mesh',
  'monogram',
] as const;

export interface PistoAccount {
  id: string;
  name: string;
  currency: string;
  kind: string;
  color?: string | null;
  icon?: string | null;
  cardDesign?: string;
  includeInTotal: boolean;
  archivedAt: string | null;
  createdAt: string;
  expectedMinor: string;
}
export interface PistoCategory {
  id: string;
  name: string;
  kind: 'income' | 'expense';
  color: string | null;
  icon: string | null;
  archivedAt: string | null;
}
export interface PistoMovement {
  id: string;
  kind: 'income' | 'expense' | 'transfer' | 'opening_balance';
  categoryId: string | null;
  occurredAt: string;
  createdAt: string;
  deletedAt: string | null;
  note: string;
  entries: { accountId: string; currency: string; amountMinor: string }[];
}
export interface PistoBackup {
  format: 'pisto';
  version: 1;
  exportedAt: string;
  workspace: { name: string; baseCurrency: string };
  accounts: PistoAccount[];
  categories: PistoCategory[];
  movements: PistoMovement[];
}
export interface PistoPlan {
  source: 'pisto';
  hash: string;
  offset: '+00:00';
  data: PistoBackup;
  accounts: (PistoAccount & {
    externalId: string;
    archived: boolean;
    openingMinor: string;
  })[];
  categories: (PistoCategory & { externalId: string; archived: boolean })[];
  movements: PistoMovement[];
  warnings: string[];
}

function fail(): never {
  throw new Error('Respaldo Pisto inválido o inconsistente.');
}
function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value))
    return fail();
  return value as Record<string, unknown>;
}
function text(value: unknown, max: number, empty = false): string {
  if (
    typeof value !== 'string' ||
    value.length > max ||
    (!empty && !value.trim())
  )
    return fail();
  return value;
}
function id(value: unknown): string {
  const result = text(value, 36);
  if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(result))
    return fail();
  return result.toLowerCase();
}
function date(value: unknown): string {
  const result = text(value, 40);
  if (
    !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$/.test(
      result,
    ) ||
    !Number.isFinite(Date.parse(result))
  )
    return fail();
  // Date.parse normalizes impossible days; reject those before restoring.
  const [year, month, day] = result.slice(0, 10).split('-').map(Number);
  const calendar = new Date(Date.UTC(year!, month! - 1, day!));
  if (calendar.toISOString().slice(0, 10) !== result.slice(0, 10))
    return fail();
  return result;
}
function nullableDate(value: unknown) {
  return value === null ? null : date(value);
}
function currency(value: unknown): string {
  const result = text(value, 3);
  if (!/^[A-Z]{3}$/.test(result)) return fail();
  return result;
}
function minor(value: unknown, aggregate = false): string {
  const result = text(value, aggregate ? 22 : 17);
  const limit = 9007199254740991n * (aggregate ? 10000n : 1n);
  if (
    !/^-?(0|[1-9]\d*)$/.test(result) ||
    BigInt(result) < -limit ||
    BigInt(result) > limit
  )
    return fail();
  return BigInt(result).toString();
}
function list(value: unknown, max: number): unknown[] {
  if (!Array.isArray(value) || value.length > max) return fail();
  return value as unknown[];
}
function choice<T extends string>(value: unknown, choices: readonly T[]): T {
  if (!choices.includes(value as T)) return fail();
  return value as T;
}
function unique(items: { id: string }[]) {
  if (new Set(items.map((item) => item.id)).size !== items.length) fail();
}
function remap(
  hash: string,
  user: string,
  type: string,
  original: string,
): string {
  const h = createHash('sha256')
    .update(`${user}:${hash}:${type}:${original}`)
    .digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

export function parsePistoBackup(buffer: Buffer, user: string): PistoPlan {
  if (buffer.length > 8 * 1024 * 1024) return fail();
  let raw: unknown;
  try {
    raw = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(buffer));
  } catch {
    return fail();
  }
  const root = object(raw),
    workspace = object(root.workspace);
  if (root.format !== 'pisto' || root.version !== 1) return fail();
  const data: PistoBackup = {
    format: 'pisto',
    version: 1,
    exportedAt: date(root.exportedAt),
    workspace: {
      name: text(workspace.name, 100),
      baseCurrency: currency(workspace.baseCurrency),
    },
    accounts: list(root.accounts, 100).map((value) => {
      const a = object(value);
      const color = a.color == null ? null : text(a.color, 7);
      const icon = a.icon == null ? null : text(a.icon, 40);
      if (typeof a.includeInTotal !== 'boolean') return fail();
      if (
        (color !== null && !/^#[a-f0-9]{6}$/i.test(color)) ||
        (icon !== null && !/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/.test(icon))
      )
        return fail();
      return {
        id: id(a.id),
        name: text(a.name, 100),
        currency: currency(a.currency),
        kind: choice(a.kind, [
          'cash',
          'bank',
          'cooperative',
          'credit',
          'other',
        ]),
        color,
        icon,
        cardDesign:
          a.cardDesign == null
            ? 'plain'
            : choice(a.cardDesign, pistoCardDesigns),
        includeInTotal: a.includeInTotal,
        archivedAt: nullableDate(a.archivedAt),
        createdAt: date(a.createdAt),
        expectedMinor: minor(a.expectedMinor, true),
      };
    }),
    categories: list(root.categories, 1002).map((value) => {
      const c = object(value);
      const color = c.color === null ? null : text(c.color, 7);
      const icon = c.icon === null ? null : text(c.icon, 40);
      if (
        (color !== null && !/^#[a-f0-9]{6}$/i.test(color)) ||
        (icon !== null && !/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/.test(icon))
      )
        return fail();
      return {
        id: id(c.id),
        name: text(c.name, 100),
        kind: choice(c.kind, ['income', 'expense']),
        color,
        icon,
        archivedAt: nullableDate(c.archivedAt),
      };
    }),
    movements: list(root.movements, 10000).map((value) => {
      const m = object(value);
      return {
        id: id(m.id),
        kind: choice(m.kind, [
          'income',
          'expense',
          'transfer',
          'opening_balance',
        ]),
        categoryId: m.categoryId === null ? null : id(m.categoryId),
        occurredAt: date(m.occurredAt),
        createdAt: date(m.createdAt),
        deletedAt: nullableDate(m.deletedAt),
        note: text(m.note, 1000, true),
        entries: list(m.entries, 2).map((value) => {
          const e = object(value);
          return {
            accountId: id(e.accountId),
            currency: currency(e.currency),
            amountMinor: minor(e.amountMinor),
          };
        }),
      };
    }),
  };
  unique(data.accounts);
  unique(data.categories);
  unique(data.movements);
  const accounts = new Map(data.accounts.map((a) => [a.id, a]));
  const categories = new Map(data.categories.map((c) => [c.id, c]));
  const balances = new Map(data.accounts.map((a) => [a.id, 0n]));
  const openings = new Map(data.accounts.map((a) => [a.id, 0n]));
  for (const m of data.movements) {
    const category =
      m.categoryId === null ? null : categories.get(m.categoryId);
    if (m.categoryId !== null && (!category || category.kind !== m.kind))
      return fail();
    if (!['income', 'expense'].includes(m.kind) && m.categoryId !== null)
      return fail();
    if (new Set(m.entries.map((e) => e.accountId)).size !== m.entries.length)
      return fail();
    if (m.entries.length !== (m.kind === 'transfer' ? 2 : 1)) return fail();
    const amounts = m.entries.map((e) => BigInt(e.amountMinor));
    if (
      amounts.some((n) => n === 0n) ||
      (m.kind === 'income' && amounts[0]! < 0n) ||
      (m.kind === 'expense' && amounts[0]! > 0n)
    )
      return fail();
    if (
      m.kind === 'transfer' &&
      (amounts.filter((n) => n < 0n).length !== 1 ||
        amounts.filter((n) => n > 0n).length !== 1 ||
        (m.entries[0]!.currency === m.entries[1]!.currency &&
          amounts[0]! + amounts[1]! !== 0n))
    )
      return fail();
    for (const e of m.entries) {
      if (accounts.get(e.accountId)?.currency !== e.currency) return fail();
      if (m.deletedAt === null) {
        balances.set(
          e.accountId,
          balances.get(e.accountId)! + BigInt(e.amountMinor),
        );
        if (m.kind === 'opening_balance')
          openings.set(
            e.accountId,
            openings.get(e.accountId)! + BigInt(e.amountMinor),
          );
      }
    }
  }
  for (const a of data.accounts)
    if (balances.get(a.id) !== BigInt(a.expectedMinor)) return fail();
  for (const items of [data.accounts, data.categories, data.movements])
    items.sort((a, b) => a.id.localeCompare(b.id));
  for (const m of data.movements)
    m.entries.sort((a, b) => a.accountId.localeCompare(b.accountId));
  // exportedAt does not affect deduplication. Owner IDs/tokens are never accepted.
  const hash = createHash('sha256')
    .update(
      `pisto-v1:${JSON.stringify({ workspace: data.workspace, accounts: data.accounts, categories: data.categories, movements: data.movements })}`,
    )
    .digest('hex');
  const mapped = (type: string, value: string) =>
    remap(hash, user, type, value);
  const mappedAccounts = data.accounts.map((a) => ({
    ...a,
    id: mapped('account', a.id),
    externalId: a.id,
    archived: a.archivedAt !== null,
    openingMinor: openings.get(a.id)!.toString(),
  }));
  const mappedCategories = data.categories.map((c) => ({
    ...c,
    id: mapped('category', c.id),
    externalId: c.id,
    archived: c.archivedAt !== null,
  }));
  const movements = data.movements.map((m) => ({
    ...m,
    externalId: m.id,
    id: mapped('movement', m.id),
    categoryId: m.categoryId === null ? null : mapped('category', m.categoryId),
    entries: m.entries.map((e) => ({
      ...e,
      accountId: mapped('account', e.accountId),
    })),
  }));
  return {
    source: 'pisto',
    hash,
    offset: '+00:00',
    data: {
      ...data,
      accounts: mappedAccounts,
      categories: mappedCategories,
      movements,
    },
    accounts: mappedAccounts,
    categories: mappedCategories,
    movements,
    warnings: [
      'Se restaurará el estado financiero, incluidos saldos iniciales, archivados y anulaciones. No se incluyen usuarios, permisos, preferencias del dispositivo ni el historial de ediciones.',
      'El respaldo contiene datos privados y no está cifrado.',
    ],
  };
}
