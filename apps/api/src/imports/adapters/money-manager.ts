import { createHash } from 'node:crypto';
import { mkdtempSync, writeFileSync, unlinkSync, rmdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { inflateRawSync, crc32 } from 'node:zlib';
import { DatabaseSync } from 'node:sqlite';

export interface ImportAccount {
  id: string;
  externalId: string;
  name: string;
  currency: string;
  includeInTotal: boolean;
  archived: boolean;
  expectedMinor: string;
  openingMinor: string;
}
export interface ImportCategory {
  id: string;
  externalId: string;
  name: string;
  kind: 'income' | 'expense';
  color: string;
  archived: boolean;
}
export interface ImportMovement {
  id: string;
  externalId: string;
  kind: 'income' | 'expense' | 'transfer';
  accountId: string;
  categoryId: string | null;
  destinationId: string | null;
  amountMinor: string;
  occurredAt: string;
  note: string;
}
export interface ImportPlan {
  hash: string;
  accounts: ImportAccount[];
  categories: ImportCategory[];
  movements: ImportMovement[];
  warnings: string[];
  offset: string;
}
type Row = Record<string, string | number | null>;
const fail = (message: string): never => {
  throw new Error(message);
};
function text(value: unknown, max: number) {
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max)
    return fail('Nombre o identificador inválido en el respaldo.');
  return value.trim();
}
function integer(value: unknown) {
  if (typeof value !== 'number' || !Number.isSafeInteger(value))
    return fail('Importe no entero o fuera de rango.');
  return BigInt(value);
}
function uuid(hash: string, key: string) {
  const h = createHash('sha256').update(`${hash}:${key}`).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}
function date(value: unknown, offset: string) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value))
    return fail('Fecha no compatible. Se esperaba una fecha local YYYY-MM-DD.');
  const parsed = new Date(`${value}T12:00:00${offset}`);
  if (
    !Number.isFinite(parsed.getTime()) ||
    value < '1900-01-01' ||
    value > '2100-12-31' ||
    new Date(`${value}T00:00:00Z`).toISOString().slice(0, 10) !== value
  )
    return fail('Fecha inválida.');
  return parsed.toISOString();
}

/** Bounded ZIP reader: extracts only the database, never arbitrary paths or photos. */
export function extractDatabase(buffer: Buffer) {
  if (buffer.length < 30 || buffer.length > 8 * 1024 * 1024)
    return fail('El respaldo debe medir como máximo 8 MB.');
  const prefix = buffer.subarray(0, 8).every((b) => b === 8) ? 8 : 0;
  let end = buffer.length - 22;
  for (; end >= Math.max(prefix, buffer.length - 65557); end--)
    if (buffer.readUInt32LE(end) === 0x06054b50) break;
  if (
    end < Math.max(prefix, buffer.length - 65557) ||
    buffer.readUInt16LE(end + 4) !== 0 ||
    buffer.readUInt16LE(end + 6) !== 0
  )
    return fail('Archivo ZIP inválido o dividido.');
  const count = buffer.readUInt16LE(end + 10);
  if (
    count < 1 ||
    count > 1000 ||
    end + 22 + buffer.readUInt16LE(end + 20) !== buffer.length
  )
    return fail('Respaldo inválido.');
  let p = prefix + buffer.readUInt32LE(end + 16),
    data: Buffer | undefined;
  for (let i = 0; i < count; i++) {
    if (p + 46 > end || buffer.readUInt32LE(p) !== 0x02014b50)
      return fail('Directorio ZIP inválido.');
    const nameLength = buffer.readUInt16LE(p + 28),
      extra = buffer.readUInt16LE(p + 30),
      comment = buffer.readUInt16LE(p + 32);
    if (p + 46 + nameLength + extra + comment > end)
      return fail('Entrada ZIP inválida.');
    const name = buffer.subarray(p + 46, p + 46 + nameLength).toString('utf8');
    if (name === 'MyFinance.db') {
      if (data) return fail('Respaldo con bases duplicadas.');
      const flags = buffer.readUInt16LE(p + 8),
        method = buffer.readUInt16LE(p + 10),
        compressed = buffer.readUInt32LE(p + 20),
        size = buffer.readUInt32LE(p + 24),
        local = prefix + buffer.readUInt32LE(p + 42);
      if (
        flags & 1 ||
        ![0, 8].includes(method) ||
        size > 32 * 1024 * 1024 ||
        local + 30 > end ||
        buffer.readUInt32LE(local) !== 0x04034b50
      )
        return fail('Base cifrada o demasiado grande.');
      const start =
        local +
        30 +
        buffer.readUInt16LE(local + 26) +
        buffer.readUInt16LE(local + 28);
      if (start + compressed > p) return fail('Contenido ZIP inválido.');
      if (
        buffer.readUInt16LE(local + 8) !== method ||
        buffer
          .subarray(local + 30, local + 30 + buffer.readUInt16LE(local + 26))
          .toString('utf8') !== name
      )
        return fail('Metadatos ZIP inconsistentes.');
      data =
        method === 8
          ? inflateRawSync(buffer.subarray(start, start + compressed), {
              maxOutputLength: 32 * 1024 * 1024,
            })
          : Buffer.from(buffer.subarray(start, start + compressed));
      if (data.length !== size || crc32(data) !== buffer.readUInt32LE(p + 16))
        return fail('La base del respaldo está dañada.');
    }
    p += 46 + nameLength + extra + comment;
  }
  if (!data || data.subarray(0, 16).toString() !== 'SQLite format 3\0')
    return fail('No encontramos la base SQLite compatible.');
  return data;
}

export function parseBackup(
  buffer: Buffer,
  offset: string,
  scope = '',
): ImportPlan {
  if (!['-06:00', '+00:00'].includes(offset))
    return fail('Zona horaria no compatible.');
  const data = extractDatabase(buffer),
    hash = createHash('sha256').update(data).digest('hex');
  const idScope = `${hash}:${scope}`;
  const directory = mkdtempSync(join(tmpdir(), 'mm-import-')),
    path = join(directory, 'source.sqlite');
  let db: DatabaseSync | undefined;
  try {
    writeFileSync(path, data, { mode: 0o600 });
    db = new DatabaseSync(path, {
      readOnly: true,
      allowExtension: false,
      enableDoubleQuotedStringLiterals: false,
    });
    const names = new Set(
      db
        .prepare(
          "SELECT name FROM sqlite_master WHERE type='table' AND sql NOT LIKE 'CREATE VIRTUAL%' ",
        )
        .all()
        .map((r) => r.name),
    );
    const read = (table: string) => {
      if (!names.has(table)) return fail('Esquema de respaldo no compatible.');
      const rows = db!
        .prepare(`SELECT * FROM "${table}" LIMIT 20001`)
        .all() as Row[];
      if (rows.length > 20000)
        return fail('El respaldo supera el límite de registros del MVP.');
      return rows;
    };
    const sourceAccounts = read('account'),
      sourceCategories = read('category'),
      balances = read('account_balance'),
      transactions = read('transaction'),
      transfers = read('transfer'),
      links = read('sync_link');
    if (
      sourceAccounts.length < 1 ||
      sourceAccounts.length > 100 ||
      sourceCategories.length > 1000 ||
      transactions.length + transfers.length > 10000
    )
      return fail('Demasiados registros para una importación.');
    const warnings = [
      'Los importes se interpretan como centavos (100 unidades = 1.00). Verifica los saldos y ejemplos antes de confirmar.',
      `Las fechas sin hora se conservan a mediodía con zona ${offset}.`,
      'Fotos, recordatorios, presupuestos, etiquetas y datos de sincronización/perfil no se importan. Las cuentas se crean como «Otra» y los iconos de categorías como «General»; puedes editarlos después.',
      'Se usa el importe en la moneda de cada cuenta. No se conservan importes alternativos ni tasas de cambio del respaldo.',
    ];
    const accounts: ImportAccount[] = sourceAccounts.map((row) => {
      const externalId = text(row.uid, 200),
        currency = text(row.currencyCode, 3);
      if (!['HNL', 'USD', 'EUR'].includes(currency))
        return fail('Moneda de cuenta no soportada por el MVP.');
      const balance = balances.filter((b) => b.uid === externalId);
      if (balance.length !== 1)
        return fail('No se puede conciliar el saldo de una cuenta.');
      return {
        id: uuid(idScope, `account:${externalId}`),
        externalId,
        name: text(row.title, 100),
        currency,
        includeInTotal: row.ignoreInBalance === 0,
        archived:
          row.isArchived === 1 || row.isRemoved === 1 || row.isActive === 0,
        expectedMinor: integer(balance[0]!.value).toString(),
        openingMinor: '0',
      };
    });
    const categories: ImportCategory[] = sourceCategories.map((row) => {
      const externalId = text(row.uid, 200);
      if (!['Income', 'Expense'].includes(String(row.type)))
        return fail('Tipo de categoría desconocido.');
      const color = integer(row.color);
      return {
        id: uuid(idScope, `category:${externalId}`),
        externalId,
        name: text(row.title, 100),
        kind: row.type === 'Income' ? 'income' : 'expense',
        color: `#${(Number(color) & 0xffffff).toString(16).padStart(6, '0')}`,
        archived: row.isArchived === 1 || row.isRemoved === 1,
      };
    });
    if (
      new Set(accounts.map((a) => a.externalId)).size !== accounts.length ||
      new Set(categories.map((c) => c.externalId)).size !== categories.length
    )
      return fail('Identificadores duplicados.');
    // Index once: scanning every link for each movement becomes quadratic on
    // large backups and consumes the small production instance's CPU budget.
    const linksByEntity = new Map<string, Row[]>();
    for (const row of links) {
      if (row.isRemoved !== 0) continue;
      const key = JSON.stringify([
        row.entityType,
        row.entityUid,
        row.otherType,
      ]);
      const matches = linksByEntity.get(key) ?? [];
      matches.push(row);
      linksByEntity.set(key, matches);
    }
    const link = (
      type: string,
      id: string,
      target: string,
      optional = false,
    ) => {
      const matches =
        linksByEntity.get(JSON.stringify([type, id, target])) ?? [];
      if (!matches.length && optional) return null;
      if (matches.length !== 1)
        return fail('Referencia ausente o ambigua en un movimiento.');
      return text(matches[0]!.otherUid, 200);
    };
    const getAccount = (id: string | null) =>
      accounts.find((a) => a.externalId === id) ??
      fail('Movimiento con cuenta desconocida.');
    const movements: ImportMovement[] = [];
    let uncategorized = 0,
      removed = 0;
    for (const row of transactions) {
      if (row.isRemoved === 1) {
        removed++;
        continue;
      }
      const externalId = text(row.uid, 200),
        kind =
          row.type === 'Income'
            ? 'income'
            : row.type === 'Expense'
              ? 'expense'
              : fail('Tipo de movimiento desconocido.');
      const account = getAccount(link('Transaction', externalId, 'Account'));
      if (row.accountCurrencyCode !== account.currency)
        return fail('Moneda de movimiento inconsistente.');
      const catId = link('Transaction', externalId, 'Category', true);
      let category = categories.find((c) => c.externalId === catId);
      if (catId && !category)
        return fail('Categoría de movimiento desconocida.');
      if (!category) {
        uncategorized++;
        const key = `uncategorized:${kind}`;
        category = categories.find((c) => c.externalId === key);
        if (!category) {
          category = {
            id: uuid(idScope, key),
            externalId: key,
            name:
              kind === 'income'
                ? 'Ingresos sin categoría'
                : 'Gastos sin categoría',
            kind,
            color: '#6366f1',
            archived: false,
          };
          categories.push(category);
        }
      }
      if (category.kind !== kind)
        return fail('Categoría incompatible con el movimiento.');
      const amount = integer(row.amountInAccountCurrency);
      if (amount <= 0n) return fail('Importe de movimiento no positivo.');
      movements.push({
        id: uuid(idScope, `transaction:${externalId}`),
        externalId: `transaction:${externalId}`,
        kind,
        accountId: account.id,
        categoryId: category.id,
        destinationId: null,
        amountMinor: amount.toString(),
        occurredAt: date(row.date, offset),
        note: typeof row.comment === 'string' ? row.comment : '',
      });
    }
    for (const row of transfers) {
      if (row.isRemoved === 1) {
        removed++;
        continue;
      }
      const externalId = text(row.uid, 200),
        from = getAccount(link('Transfer', externalId, 'FromAccount')),
        to = getAccount(link('Transfer', externalId, 'ToAccount'));
      const amount = integer(row.fromAmount);
      // Older same-currency backups omit destination amount/currency entirely.
      const implied = row.toAmount === null && row.toCurrencyCode === null;
      if (
        from.id === to.id ||
        from.currency !== to.currency ||
        row.fromCurrencyCode !== from.currency ||
        (!implied &&
          (row.toCurrencyCode !== to.currency ||
            amount !== integer(row.toAmount))) ||
        amount <= 0n
      )
        return fail(
          'Transferencia incompatible: requiere cuentas distintas, misma moneda e importes iguales.',
        );
      if (
        implied &&
        !warnings.some((w) => w.startsWith('Transferencias antiguas'))
      )
        warnings.push(
          'Transferencias antiguas sin importe de destino: se usará el mismo importe de origen, únicamente entre cuentas de la misma moneda.',
        );
      movements.push({
        id: uuid(idScope, `transfer:${externalId}`),
        externalId: `transfer:${externalId}`,
        kind: 'transfer',
        accountId: from.id,
        categoryId: null,
        destinationId: to.id,
        amountMinor: amount.toString(),
        occurredAt: date(row.date, offset),
        note: typeof row.comment === 'string' ? row.comment : '',
      });
    }
    if (
      new Set(movements.map((m) => m.externalId)).size !== movements.length ||
      movements.some((m) => m.note.length > 1000)
    )
      return fail('Movimientos duplicados o notas de más de 1000 caracteres.');
    for (const account of accounts) {
      let delta = 0n;
      for (const m of movements) {
        if (m.accountId === account.id)
          delta += BigInt(m.amountMinor) * (m.kind === 'income' ? 1n : -1n);
        if (m.destinationId === account.id) delta += BigInt(m.amountMinor);
      }
      const opening = BigInt(account.expectedMinor) - delta;
      if (opening > 9007199254740991n || opening < -9007199254740991n)
        return fail('Saldo inicial de conciliación fuera de rango.');
      account.openingMinor = opening.toString();
    }
    warnings.push(
      `${uncategorized} movimientos sin categoría se asignarán a categorías explícitas de importación.`,
      `${removed} movimientos eliminados en origen se omiten. Los recursos retirados se conservarán como archivados.`,
      'Los saldos iniciales se deducen del saldo final menos el historial; no son movimientos originales del respaldo.',
    );
    return { hash, accounts, categories, movements, warnings, offset };
  } finally {
    db?.close();
    try {
      unlinkSync(path);
    } finally {
      rmdirSync(directory);
    }
  }
}
