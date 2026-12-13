import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { createHash, randomBytes } from 'node:crypto';
import type { PoolClient } from 'pg';
import { DatabaseService } from '../database/database.service.js';
import { TransactionsService } from '../transactions/transactions.service.js';
import { parseBankEmail, type BankEmail } from './bank-notices.js';
import type { ConfirmPendingDto, PendingQueryDto } from './inbox.dto.js';

const KEY_PREFIX = 'pisto_nk_';

export const hashNoticeKey = (key: string) =>
  createHash('sha256').update(key, 'utf8').digest('hex');

export interface PendingMovement {
  id: string;
  provider: string;
  kind: string;
  amount_minor: string;
  currency: string;
  occurred_at: Date;
  description: string;
  instrument: string | null;
  counterpart: string | null;
  reference: string | null;
  status: string;
  received_at: Date;
  suggested_account_id: string | null;
  duplicate: { id: string; note: string; occurred_at: string } | null;
  related_id: string | null;
}

@Injectable()
export class InboxService {
  constructor(
    private readonly database: DatabaseService,
    private readonly transactions: TransactionsService,
  ) {}

  /**
   * Recibe un correo con la llave de avisos. El correo se interpreta aquí y
   * solo se guarda el movimiento sugerido, nunca el correo.
   */
  async ingest(authorization: string | undefined, email: BankEmail) {
    const key = /^Bearer (pisto_nk_[A-Za-z0-9_-]{43})$/.exec(
      authorization ?? '',
    )?.[1];
    if (!key) throw new UnauthorizedException('A notice key is required');
    const parsed = parseBankEmail(email);
    const notice = 'notice' in parsed ? parsed.notice : null;
    // Sin sesión: la función comprueba la llave y elige el espacio.
    const status = await this.database.withUser('', async (client) => {
      if (!notice) {
        const checked = await client.query<{ ok: boolean }>(
          'SELECT private.check_notice_key($1) AS ok',
          [hashNoticeKey(key)],
        );
        return checked.rows[0]?.ok ? 'ignored' : null;
      }
      const fingerprint = createHash('sha256')
        .update(
          JSON.stringify([
            notice.provider,
            notice.kind,
            notice.amountMinor,
            notice.currency,
            notice.occurredAt,
            notice.instrument,
            notice.description,
            notice.reference,
          ]),
        )
        .digest('hex');
      const result = await client.query<{ status: string | null }>(
        'SELECT private.add_pending_movement($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) AS status',
        [
          hashNoticeKey(key),
          notice.provider,
          fingerprint,
          notice.kind,
          notice.amountMinor,
          notice.currency,
          notice.occurredAt,
          notice.description,
          notice.instrument,
          notice.counterpart,
          notice.reference,
        ],
      );
      return result.rows[0]?.status ?? null;
    });
    if (status === null)
      throw new UnauthorizedException('The notice key is not valid');
    if (!notice)
      return {
        status: 'ignored',
        reason: (parsed as { ignored: string }).ignored,
      };
    return { status };
  }

  list(userId: string, workspaceId: string, query: PendingQueryDto) {
    return this.database.withUser(
      userId,
      async (client) => {
        await this.workspace(client, workspaceId);
        const rows = await client.query<PendingMovement>(
          `SELECT p.id,p.provider,p.kind,p.amount_minor::text,p.currency,p.occurred_at,p.description,
             p.instrument,p.counterpart,p.reference,p.status,p.received_at,
             (SELECT i.account_id FROM public.notice_instruments i
                JOIN public.accounts a ON a.workspace_id=i.workspace_id AND a.id=i.account_id AND a.archived_at IS NULL
                WHERE i.workspace_id=p.workspace_id AND i.provider=p.provider AND i.instrument=p.instrument) AS suggested_account_id,
             (SELECT jsonb_build_object('id',t.id,'note',t.note,'occurred_at',t.occurred_at)
                FROM public.financial_transactions t
                WHERE t.workspace_id=p.workspace_id AND t.deleted_at IS NULL AND t.id<>p.id
                  AND t.occurred_at BETWEEN p.occurred_at - interval '36 hours' AND p.occurred_at + interval '36 hours'
                  AND EXISTS(SELECT 1 FROM public.transaction_entries e WHERE e.workspace_id=t.workspace_id
                    AND e.transaction_id=t.id AND abs(e.amount_minor)=p.amount_minor AND e.currency=p.currency)
                ORDER BY abs(extract(epoch FROM t.occurred_at-p.occurred_at)) LIMIT 1) AS duplicate,
             (SELECT o.id FROM public.pending_movements o
                WHERE o.workspace_id=p.workspace_id AND o.id<>p.id AND o.status='pending'
                  AND o.provider<>p.provider AND o.amount_minor=p.amount_minor AND o.currency=p.currency
                  AND o.occurred_at BETWEEN p.occurred_at - interval '2 hours' AND p.occurred_at + interval '2 hours'
                ORDER BY abs(extract(epoch FROM o.occurred_at-p.occurred_at)) LIMIT 1) AS related_id
           FROM public.pending_movements p
           WHERE p.workspace_id=$1 AND p.status=$2
           ORDER BY p.occurred_at DESC,p.id DESC LIMIT 300`,
          [workspaceId, query.status],
        );
        return { items: rows.rows };
      },
      true,
    );
  }

  /**
   * Guarda el movimiento con el mismo id del aviso: repetir la confirmación
   * con los mismos datos no lo duplica.
   */
  confirm(
    userId: string,
    workspaceId: string,
    id: string,
    data: ConfirmPendingDto,
  ) {
    return this.database.withUser(userId, async (client) => {
      const pending = await client.query<{ status: string }>(
        'SELECT status FROM public.pending_movements WHERE workspace_id=$1 AND id=$2',
        [workspaceId, id],
      );
      if (!pending.rows[0])
        throw new NotFoundException('Pending movement not found');
      if (pending.rows[0].status === 'discarded')
        throw new ConflictException('Pending movement was discarded');
      const movement = await this.transactions.saveWith(
        client,
        workspaceId,
        id,
        data,
      );
      await this.write(
        client,
        'SELECT private.resolve_pending_movement($1,$2,$3,$4)',
        [workspaceId, id, 'confirmed', data.accountId],
      );
      return movement;
    });
  }

  setStatus(
    userId: string,
    workspaceId: string,
    id: string,
    status: 'discarded' | 'pending',
  ) {
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        'SELECT private.resolve_pending_movement($1,$2,$3,NULL)',
        [workspaceId, id, status],
      );
      return { id, status };
    });
  }

  keys(userId: string, workspaceId: string) {
    return this.database.withUser(userId, async (client) => {
      await this.workspace(client, workspaceId);
      const rows = await client.query(
        `SELECT id,hint,created_at,last_used_at FROM public.notice_keys
         WHERE workspace_id=$1 AND revoked_at IS NULL ORDER BY created_at`,
        [workspaceId],
      );
      return { items: rows.rows };
    });
  }

  /** La llave se muestra una sola vez: la base de datos guarda su hash. */
  createKey(userId: string, workspaceId: string) {
    const key = KEY_PREFIX + randomBytes(32).toString('base64url');
    const hint = key.slice(-4);
    return this.database.withUser(userId, async (client) => {
      const result = await this.write<{ id: string }>(
        client,
        'SELECT private.create_notice_key($1,$2,$3) AS id',
        [workspaceId, hashNoticeKey(key), hint],
      );
      return { id: result.rows[0].id, key, hint };
    });
  }

  revokeKey(userId: string, workspaceId: string, id: string) {
    return this.database.withUser(userId, async (client) => {
      await this.write(client, 'SELECT private.revoke_notice_key($1,$2)', [
        workspaceId,
        id,
      ]);
      return { id, revoked: true };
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

  private async write<T extends object = object>(
    client: PoolClient,
    sql: string,
    args: unknown[],
  ) {
    try {
      return await client.query<T>(sql, args);
    } catch (error) {
      const code = (error as { code?: string }).code;
      if (code === '42501')
        throw new ForbiddenException('Workspace write access denied');
      if (code === '23505')
        throw new ConflictException('Pending movement was already resolved');
      if (code === '23514')
        throw new BadRequestException('Too many notice keys');
      if (code === '22023' || code === '23503')
        throw new BadRequestException('Invalid pending movement data');
      if (code === 'P0002') throw new NotFoundException('Not found');
      throw error;
    }
  }
}
