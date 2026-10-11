import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
} from '@nestjs/common';
import { DatabaseService } from '../database/database.service.js';
import { CreateWorkspaceDto } from './workspaces.dto.js';
@Injectable()
export class WorkspacesService {
  constructor(private readonly database: DatabaseService) {}
  create(user: string, data: CreateWorkspaceDto) {
    return this.database.withUser(user, async (client) => {
      try {
        const result = await client.query<{ id: string }>(
          'SELECT private.create_workspace($1,$2,$3,$4) AS id',
          [
            data.operationId,
            data.name,
            data.baseCurrency,
            data.defaultCategories,
          ],
        );
        const workspace = await client.query(
          'SELECT w.id,w.name,w.base_currency,m.role FROM public.workspaces w JOIN public.workspace_members m ON m.workspace_id=w.id WHERE w.id=$1 AND m.user_id=$2',
          [result.rows[0]!.id, user],
        );
        return workspace.rows[0] as {
          id: string;
          name: string;
          base_currency: string;
          role: string;
        };
      } catch (error) {
        const code = (error as { code?: string }).code;
        if (code === '23505')
          throw new ConflictException(
            'Este intento ya creó un espacio con otros datos.',
          );
        if (code === '22023')
          throw new BadRequestException(
            'Revisa el nombre y la moneda del espacio.',
          );
        if (code === '42501') throw new ForbiddenException();
        throw error;
      }
    });
  }
}
