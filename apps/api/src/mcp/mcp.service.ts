import { BadRequestException, Injectable } from '@nestjs/common';
import { AccountsService } from '../accounts/accounts.service.js';
import { DatabaseService } from '../database/database.service.js';
import { StatisticsService } from '../statistics/statistics.service.js';
import { TransactionsService } from '../transactions/transactions.service.js';

type Arguments = Record<string, unknown>;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const date = /^\d{4}-\d{2}-\d{2}$/;
const timestamp = /^\d{4}-\d{2}-\d{2}T.*(?:Z|[+-]\d{2}:\d{2})$/;

function requiredString(args: Arguments, key: string, pattern: RegExp): string {
  const value = args[key];
  if (typeof value !== 'string' || !pattern.test(value))
    throw new BadRequestException(`Invalid ${key}`);
  return value;
}
function optionalString(
  args: Arguments,
  key: string,
  pattern: RegExp,
): string | undefined {
  if (args[key] === undefined) return undefined;
  return requiredString(args, key, pattern);
}

export const tools = [
  {
    name: 'list_workspaces',
    description:
      'Lista los espacios financieros a los que tiene acceso el usuario.',
    inputSchema: {
      type: 'object',
      properties: {},
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
    _meta: { securitySchemes: [{ type: 'oauth2', scopes: [] }] },
  },
  {
    name: 'get_balances',
    description:
      'Consulta cuentas y saldos actuales de un espacio. El total incluye solo cuentas marcadas para el saldo total y se separa por moneda.',
    inputSchema: {
      type: 'object',
      properties: {
        workspace_id: { type: 'string', format: 'uuid' },
        account_id: { type: 'string', format: 'uuid' },
      },
      required: ['workspace_id'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
    _meta: { securitySchemes: [{ type: 'oauth2', scopes: [] }] },
  },
  {
    name: 'list_movements',
    description:
      'Consulta hasta 50 movimientos recientes de un espacio, con filtros opcionales. Las fechas usan ISO 8601 y el límite superior es exclusivo.',
    inputSchema: {
      type: 'object',
      properties: {
        workspace_id: { type: 'string', format: 'uuid' },
        account_id: { type: 'string', format: 'uuid' },
        from: { type: 'string', format: 'date-time' },
        to: { type: 'string', format: 'date-time' },
        limit: { type: 'integer', minimum: 1, maximum: 50 },
        offset: { type: 'integer', minimum: 0, maximum: 10000 },
      },
      required: ['workspace_id'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
    _meta: { securitySchemes: [{ type: 'oauth2', scopes: [] }] },
  },
  {
    name: 'get_spending_summary',
    description:
      'Resume ingresos, gastos y categorías entre dos fechas inclusivas de un espacio, separados por moneda. No suma monedas diferentes.',
    inputSchema: {
      type: 'object',
      properties: {
        workspace_id: { type: 'string', format: 'uuid' },
        account_id: { type: 'string', format: 'uuid' },
        from: { type: 'string', format: 'date' },
        to: { type: 'string', format: 'date' },
      },
      required: ['workspace_id', 'from', 'to'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
    _meta: { securitySchemes: [{ type: 'oauth2', scopes: [] }] },
  },
] as const;

@Injectable()
export class McpService {
  constructor(
    private readonly database: DatabaseService,
    private readonly accounts: AccountsService,
    private readonly transactions: TransactionsService,
    private readonly statistics: StatisticsService,
  ) {}

  async call(userId: string, name: string, args: Arguments) {
    if (!tools.some((tool) => tool.name === name))
      throw new BadRequestException('Unknown tool');
    const allowed = new Set<string>(
      Object.keys(
        tools.find((tool) => tool.name === name)!.inputSchema.properties,
      ),
    );
    if (Object.keys(args).some((key) => !allowed.has(key)))
      throw new BadRequestException('Unknown argument');
    if (name === 'list_workspaces') {
      const identity = await this.database.getIdentity(userId);
      return { workspaces: identity.workspaces };
    }
    const workspaceId = requiredString(args, 'workspace_id', uuid);
    const accountId = optionalString(args, 'account_id', uuid);
    if (name === 'get_balances') {
      const accounts = await this.accounts.list(userId, workspaceId, 'all');
      if (accountId && !accounts.some((account) => account.id === accountId))
        throw new BadRequestException('Account not found in workspace');
      const selected = accountId
        ? accounts.filter((account) => account.id === accountId)
        : accounts;
      const totals = new Map<string, bigint>();
      for (const account of selected) {
        if (accountId || account.include_in_total)
          totals.set(
            account.currency,
            (totals.get(account.currency) ?? 0n) +
              BigInt(account.balance_minor),
          );
      }
      return {
        workspace_id: workspaceId,
        accounts: selected.map(
          ({
            id,
            name,
            currency,
            kind,
            include_in_total,
            balance_minor,
            archived_at,
          }) => ({
            id,
            name,
            currency,
            kind,
            include_in_total,
            balance_minor,
            archived_at,
          }),
        ),
        totals: [...totals].map(([currency, balance]) => ({
          currency,
          balance_minor: balance.toString(),
        })),
        amounts_are_minor_units: true,
      };
    }
    if (name === 'list_movements') {
      const from = optionalString(args, 'from', timestamp);
      const to = optionalString(args, 'to', timestamp);
      const limit = args.limit === undefined ? 25 : args.limit;
      const offset = args.offset === undefined ? 0 : args.offset;
      if (
        typeof limit !== 'number' ||
        !Number.isInteger(limit) ||
        limit < 1 ||
        limit > 50 ||
        typeof offset !== 'number' ||
        !Number.isInteger(offset) ||
        offset < 0 ||
        offset > 10000
      )
        throw new BadRequestException('Invalid pagination');
      return this.transactions.list(userId, workspaceId, {
        accountId,
        from,
        to,
        limit,
        offset,
        includeCancelled: false,
      });
    }
    const from = requiredString(args, 'from', date);
    const to = requiredString(args, 'to', date);
    const days =
      (Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) /
      86400000;
    if (!Number.isFinite(days) || days < 0 || days > 366)
      throw new BadRequestException('Date range must be at most 367 days');
    const result = await this.statistics.report(userId, workspaceId, {
      from,
      to,
      accountId,
    });
    return {
      timezone: result.timezone,
      from,
      to,
      totals: result.totals,
      categories: result.categories,
      amounts_are_minor_units: true,
    };
  }
}
