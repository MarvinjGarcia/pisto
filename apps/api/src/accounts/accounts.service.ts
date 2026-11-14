import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import type { PoolClient } from 'pg';
import { DatabaseService } from '../database/database.service.js';
import type { CreateAccountDto, UpdateAccountDto } from './accounts.dto.js';
import { accountQuery } from './account-query.js';

export interface Account {
  id: string;
  workspace_id: string;
  name: string;
  kind: string;
  currency: string;
  color: string | null;
  icon: string | null;
  card_design: string;
  include_in_total: boolean;
  balance_minor: string;
  archived_at: string | null;
}

@Injectable()
export class AccountsService {
  constructor(private readonly database: DatabaseService) {}

  async list(
    userId: string,
    workspaceId: string,
    status: 'active' | 'archived' | 'all' = 'active',
  ) {
    return this.database.withUser(userId, async (client) => {
      const workspace = await client.query(
        'SELECT id FROM public.workspaces WHERE id=$1',
        [workspaceId],
      );
      if (!workspace.rows.length)
        throw new NotFoundException('Workspace not found');
      return (
        await client.query<Account>(
          `${accountQuery} ${status === 'all' ? '' : status === 'archived' ? 'AND a.archived_at IS NOT NULL' : 'AND a.archived_at IS NULL'} ORDER BY a.created_at,a.id`,
          [workspaceId],
        )
      ).rows;
    });
  }

  async create(userId: string, workspaceId: string, data: CreateAccountDto) {
    if (
      BigInt(data.openingBalanceMinor) > 9007199254740991n ||
      BigInt(data.openingBalanceMinor) < -9007199254740991n
    ) {
      throw new BadRequestException(
        'Opening balance exceeds the supported range',
      );
    }
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        data.cardDesign === undefined
          ? 'SELECT private.create_account($1,$2,$3,$4,$5,$6,$7,$8,$9)'
          : 'SELECT private.create_account_with_design($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',
        [
          workspaceId,
          data.operationId,
          data.name,
          data.kind,
          data.currency,
          data.openingBalanceMinor,
          data.includeInTotal,
          data.color ?? null,
          data.icon ?? null,
          ...(data.cardDesign === undefined ? [] : [data.cardDesign]),
        ],
      );
      return this.get(client, workspaceId, data.operationId);
    });
  }

  async update(
    userId: string,
    workspaceId: string,
    accountId: string,
    data: UpdateAccountDto,
  ) {
    if (
      data.balanceMinor !== undefined &&
      (data.expectedBalanceMinor === undefined ||
        !data.adjustmentOperationId ||
        [data.balanceMinor, data.expectedBalanceMinor].some(
          (value) =>
            BigInt(value) > 9007199254740991n ||
            BigInt(value) < -9007199254740991n,
        ))
    )
      throw new BadRequestException('Invalid balance adjustment');
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        data.balanceMinor === undefined
          ? 'SELECT private.update_account($1,$2,$3,$4,$5,$6,$7)'
          : 'SELECT private.update_account_with_balance($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',
        [
          workspaceId,
          accountId,
          data.name,
          data.kind,
          data.includeInTotal,
          data.color ?? null,
          data.icon ?? null,
          ...(data.balanceMinor === undefined
            ? []
            : [
                data.balanceMinor,
                data.expectedBalanceMinor,
                data.adjustmentOperationId,
              ]),
        ],
      );
      if (data.cardDesign !== undefined) {
        await this.write(
          client,
          'SELECT private.set_account_card_design($1,$2,$3)',
          [workspaceId, accountId, data.cardDesign],
        );
      }
      return this.get(client, workspaceId, accountId);
    });
  }

  async setArchived(
    userId: string,
    workspaceId: string,
    accountId: string,
    archived: boolean,
  ) {
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        'SELECT private.set_account_archived($1,$2,$3)',
        [workspaceId, accountId, archived],
      );
      return this.get(client, workspaceId, accountId);
    });
  }

  private async get(
    client: PoolClient,
    workspaceId: string,
    accountId: string,
  ) {
    const result = await client.query<Account>(`${accountQuery} AND a.id=$2`, [
      workspaceId,
      accountId,
    ]);
    if (!result.rows[0]) throw new NotFoundException('Account not found');
    return result.rows[0];
  }

  private async write(client: PoolClient, sql: string, values: unknown[]) {
    try {
      await client.query(sql, values);
    } catch (error) {
      const code = (error as { code?: string }).code;
      if (code === '42501')
        throw new ForbiddenException('Workspace write access denied');
      if (code === '23505')
        throw new ConflictException(
          'Creation attempt already used with different data',
        );
      if (code === 'P0003')
        throw new ConflictException(
          'El saldo cambió. Actualiza la cuenta antes de ajustar de nuevo.',
        );
      if (code === 'P0002') throw new NotFoundException('Account not found');
      if (code === '22023')
        throw new BadRequestException('Invalid account data');
      throw error;
    }
  }
}
