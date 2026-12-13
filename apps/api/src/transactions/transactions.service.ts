import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import type { PoolClient } from 'pg';
import { DatabaseService } from '../database/database.service.js';
import type {
  CreateMovementDto,
  MovementDto,
  MovementQueryDto,
  NoteSuggestionsQueryDto,
} from './transactions.dto.js';

/**
 * Una nota más larga es una frase, no un detalle que se repita («Netflix»,
 * «Uber»): no se sugiere. La app móvil aplica la misma regla en
 * `note_suggestions.dart` cuando no puede consultar al servidor.
 */
export const MAX_SUGGESTED_NOTE_LENGTH = 24;

export interface Movement {
  id: string;
  kind: string;
  category_id: string | null;
  category_name: string | null;
  occurred_at: Date;
  note: string;
  deleted_at: Date | null;
  entries: {
    account_id: string;
    account_name: string;
    currency: string;
    amount_minor: string;
  }[];
}
const selectMovement = `SELECT t.id,t.kind,t.category_id,c.name AS category_name,t.occurred_at,t.note,t.deleted_at,
  (SELECT jsonb_agg(jsonb_build_object('account_id',a.id,'account_name',a.name,'currency',e.currency,'amount_minor',e.amount_minor::text) ORDER BY e.amount_minor,a.id)
    FROM public.transaction_entries e JOIN public.accounts a ON a.id=e.account_id AND a.workspace_id=e.workspace_id
    WHERE e.workspace_id=t.workspace_id AND e.transaction_id=t.id) AS entries
  FROM public.financial_transactions t LEFT JOIN public.categories c ON c.id=t.category_id AND c.workspace_id=t.workspace_id`;

// Búsqueda sin mayúsculas ni tildes. La misma tabla se aplica al texto de la base
// de datos (translate) y al de la persona (foldSearchText), de modo que coinciden
// con independencia de la configuración regional de PostgreSQL.
const accentFrom = 'áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ';
const accentTo = 'aaaaaeeeeiiiiooooouuuuncaaaaaeeeeiiiiooooouuuunc';
export const fold = (sql: string) =>
  `translate(lower(${sql}),'${accentFrom}','${accentTo}')`;
export function foldSearchText(value: string): string {
  let folded = '';
  for (const char of value.toLowerCase()) {
    const index = accentFrom.indexOf(char);
    folded += index >= 0 ? accentTo[index] : char;
  }
  return folded;
}
// Lo que se lee en la fila cuando no hay nota ni categoría: «Transferencia» o «Saldo inicial».
const kindLabel = `CASE t.kind WHEN 'transfer' THEN 'transferencia' WHEN 'opening_balance' THEN 'saldo inicial' ELSE '' END`;
const search = `($8::text IS NULL OR strpos(${fold('t.note')},$8)>0 OR strpos(${kindLabel},$8)>0
  OR EXISTS(SELECT 1 FROM public.categories c WHERE c.workspace_id=t.workspace_id AND c.id=t.category_id AND strpos(${fold('c.name')},$8)>0)
  OR EXISTS(SELECT 1 FROM public.transaction_entries e JOIN public.accounts a ON a.workspace_id=e.workspace_id AND a.id=e.account_id
    WHERE e.workspace_id=t.workspace_id AND e.transaction_id=t.id AND strpos(${fold('a.name')},$8)>0))`;
const filters = `t.workspace_id=$1 AND ($2::boolean OR t.deleted_at IS NULL)
  AND ($3::text IS NULL OR t.kind=$3) AND ($4::uuid IS NULL OR EXISTS(SELECT 1 FROM public.transaction_entries e WHERE e.transaction_id=t.id AND e.workspace_id=t.workspace_id AND e.account_id=$4))
  AND ($5::uuid IS NULL OR t.category_id=$5) AND ($6::timestamptz IS NULL OR t.occurred_at >= $6) AND ($7::timestamptz IS NULL OR t.occurred_at < $7)
  AND ${search}`;

@Injectable()
export class TransactionsService {
  constructor(private readonly database: DatabaseService) {}
  async list(userId: string, workspaceId: string, query: MovementQueryDto) {
    if (query.from && query.to && new Date(query.from) >= new Date(query.to))
      throw new BadRequestException('Invalid date range');
    return this.database.withUser(
      userId,
      async (client) => {
        await this.workspace(client, workspaceId);
        const args = [
          workspaceId,
          query.includeCancelled,
          query.kind ?? null,
          query.accountId ?? null,
          query.categoryId ?? null,
          query.from ?? null,
          query.to ?? null,
          query.q ? foldSearchText(query.q) : null,
        ];
        const rows = await client.query<Movement>(
          `${selectMovement} WHERE ${filters} ORDER BY t.occurred_at DESC,t.id DESC LIMIT $9 OFFSET $10`,
          [...args, query.limit, query.offset],
        );
        const totals = await client.query(
          `SELECT count(*)::int AS total FROM public.financial_transactions t WHERE ${filters}`,
          args,
        );
        const summary = await client.query<{
          currency: string;
          income_minor: string;
          expense_minor: string;
        }>(
          `WITH filtered_transactions AS MATERIALIZED (
          SELECT t.id,t.kind FROM public.financial_transactions t
          WHERE ${filters} AND t.deleted_at IS NULL
        ), workspace_entries AS MATERIALIZED (
          SELECT transaction_id,currency,amount_minor FROM public.transaction_entries
          WHERE workspace_id=$1
        ) SELECT e.currency,
        coalesce(sum(e.amount_minor) FILTER (WHERE t.kind='income'),0)::text AS income_minor,
        coalesce(-sum(e.amount_minor) FILTER (WHERE t.kind='expense'),0)::text AS expense_minor
        FROM filtered_transactions t JOIN workspace_entries e ON e.transaction_id=t.id
        GROUP BY e.currency ORDER BY e.currency`,
          args,
        );
        return {
          items: rows.rows,
          total: totals.rows[0].total,
          summary: summary.rows,
          limit: query.limit,
          offset: query.offset,
        };
      },
      true,
    );
  }
  /**
   * Notas que ya se escribieron en movimientos activos del mismo tipo y
   * categoría, agrupadas sin mayúsculas ni tildes: las más usadas primero y, a
   * igualdad, las más recientes. Cada grupo se muestra con su grafía más
   * reciente. Solo se ofrecen notas cortas: una frase no se repite. Es lectura
   * pura (sin migración); la base de datos aplica los permisos del usuario.
   */
  async noteSuggestions(
    userId: string,
    workspaceId: string,
    query: NoteSuggestionsQueryDto,
  ) {
    if (query.kind !== 'transfer' && !query.categoryId)
      throw new BadRequestException(
        'categoryId is required for income and expense',
      );
    return this.database.withUser(
      userId,
      async (client) => {
        await this.workspace(client, workspaceId);
        const rows = await client.query<{
          note: string;
          uses: number;
          last_used_at: Date;
        }>(
          `WITH tidy AS (
            SELECT regexp_replace(btrim(t.note),'\\s+',' ','g') AS note, t.occurred_at
            FROM public.financial_transactions t
            WHERE t.workspace_id=$1 AND t.deleted_at IS NULL AND t.kind=$2
              AND t.category_id IS NOT DISTINCT FROM $3::uuid
          ), usable AS (
            SELECT note, occurred_at, ${fold('note')} AS folded FROM tidy
            WHERE note<>'' AND char_length(note)<=$4
          )
          SELECT (array_agg(note ORDER BY occurred_at DESC))[1] AS note,
            count(*)::int AS uses, max(occurred_at) AS last_used_at
          FROM usable GROUP BY folded
          ORDER BY uses DESC, last_used_at DESC, folded LIMIT $5`,
          [
            workspaceId,
            query.kind,
            query.kind === 'transfer' ? null : query.categoryId,
            MAX_SUGGESTED_NOTE_LENGTH,
            query.limit,
          ],
        );
        return { items: rows.rows };
      },
      true,
    );
  }
  create(userId: string, workspaceId: string, data: CreateMovementDto) {
    return this.save(userId, workspaceId, data.operationId, data, false);
  }
  update(userId: string, workspaceId: string, id: string, data: MovementDto) {
    return this.save(userId, workspaceId, id, data, true);
  }
  private async save(
    userId: string,
    workspaceId: string,
    id: string,
    data: MovementDto,
    update: boolean,
  ) {
    return this.database.withUser(userId, (client) =>
      this.saveWith(client, workspaceId, id, data, update),
    );
  }
  /**
   * Guarda dentro de una transacción ya abierta: la bandeja «Por confirmar»
   * guarda el movimiento y marca el aviso en la misma operación.
   */
  async saveWith(
    client: PoolClient,
    workspaceId: string,
    id: string,
    data: MovementDto,
    update = false,
  ) {
    const amount = BigInt(data.amountMinor);
    if (amount < 1n || amount > 9007199254740991n)
      throw new BadRequestException('Invalid amount');
    await this.write(
      client,
      'SELECT private.save_transaction($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',
      [
        workspaceId,
        id,
        data.kind,
        data.accountId,
        data.categoryId ?? null,
        data.destinationAccountId ?? null,
        data.amountMinor,
        data.occurredAt,
        data.note,
        update,
      ],
    );
    return this.get(client, workspaceId, id);
  }
  cancel(userId: string, workspaceId: string, id: string) {
    return this.database.withUser(userId, async (client) => {
      await this.write(client, 'SELECT private.cancel_transaction($1,$2)', [
        workspaceId,
        id,
      ]);
      return this.get(client, workspaceId, id);
    });
  }
  restore(userId: string, workspaceId: string, id: string) {
    return this.database.withUser(userId, async (client) => {
      await this.write(client, 'SELECT private.restore_transaction($1,$2)', [
        workspaceId,
        id,
      ]);
      return this.get(client, workspaceId, id);
    });
  }
  revisions(userId: string, workspaceId: string, id: string) {
    return this.database.withUser(userId, async (client) => {
      await this.get(client, workspaceId, id);
      return (
        await client.query(
          'SELECT id,action,snapshot,created_at FROM public.transaction_revisions WHERE workspace_id=$1 AND transaction_id=$2 ORDER BY created_at,id',
          [workspaceId, id],
        )
      ).rows;
    });
  }
  private async workspace(client: PoolClient, id: string) {
    if (
      !(
        await client.query('SELECT id FROM public.workspaces WHERE id=$1', [id])
      ).rows.length
    )
      throw new NotFoundException('Workspace not found');
  }
  private async get(client: PoolClient, workspace: string, id: string) {
    const result = await client.query<Movement>(
      `${selectMovement} WHERE t.workspace_id=$1 AND t.id=$2`,
      [workspace, id],
    );
    if (!result.rows[0]) throw new NotFoundException('Movement not found');
    return result.rows[0];
  }
  private async write(client: PoolClient, sql: string, args: unknown[]) {
    try {
      await client.query(sql, args);
    } catch (error) {
      const code = (error as { code?: string }).code;
      if (code === '42501')
        throw new ForbiddenException('Workspace write access denied');
      if (code === '23505')
        throw new ConflictException('Movement already exists or is cancelled');
      if (code === '22023' || code === '23503' || code === '23514')
        throw new BadRequestException('Invalid movement data');
      if (code === 'P0002') throw new NotFoundException('Movement not found');
      throw error;
    }
  }
}
