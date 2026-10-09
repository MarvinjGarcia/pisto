import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import type { PoolClient } from 'pg';
import { DatabaseService } from '../database/database.service.js';
import type { CreateCategoryDto, UpdateCategoryDto } from './categories.dto.js';

export interface Category {
  id: string;
  workspace_id: string;
  name: string;
  kind: 'income' | 'expense';
  color: string | null;
  icon: string | null;
  archived_at: string | null;
}
const categoryQuery = `SELECT id,workspace_id,name,kind,color,icon,archived_at FROM public.categories
  WHERE workspace_id=$1`;

@Injectable()
export class CategoriesService {
  constructor(private readonly database: DatabaseService) {}

  list(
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
        await client.query<Category>(
          `${categoryQuery} ${status === 'all' ? '' : status === 'archived' ? 'AND archived_at IS NOT NULL' : 'AND archived_at IS NULL'} ORDER BY kind,name,id`,
          [workspaceId],
        )
      ).rows;
    });
  }

  create(userId: string, workspaceId: string, data: CreateCategoryDto) {
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        'SELECT private.create_category($1,$2,$3,$4,$5,$6)',
        [
          workspaceId,
          data.operationId,
          data.name,
          data.kind,
          data.color,
          data.icon,
        ],
      );
      return this.get(client, workspaceId, data.operationId);
    });
  }

  update(
    userId: string,
    workspaceId: string,
    categoryId: string,
    data: UpdateCategoryDto,
  ) {
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        'SELECT private.update_category($1,$2,$3,$4,$5)',
        [workspaceId, categoryId, data.name, data.color, data.icon],
      );
      return this.get(client, workspaceId, categoryId);
    });
  }

  setArchived(
    userId: string,
    workspaceId: string,
    categoryId: string,
    archived: boolean,
  ) {
    return this.database.withUser(userId, async (client) => {
      await this.write(
        client,
        'SELECT private.set_category_archived($1,$2,$3)',
        [workspaceId, categoryId, archived],
      );
      return this.get(client, workspaceId, categoryId);
    });
  }

  private async get(
    client: PoolClient,
    workspaceId: string,
    categoryId: string,
  ) {
    const result = await client.query<Category>(`${categoryQuery} AND id=$2`, [
      workspaceId,
      categoryId,
    ]);
    if (!result.rows[0]) throw new NotFoundException('Category not found');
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
      if (code === '22023')
        throw new BadRequestException('Invalid category data');
      if (code === 'P0002') throw new NotFoundException('Category not found');
      throw error;
    }
  }
}
