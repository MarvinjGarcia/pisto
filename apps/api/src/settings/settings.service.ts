import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DatabaseService } from '../database/database.service.js';
import { ProfileSettingsDto, WorkspaceSettingsDto } from './settings.dto.js';
@Injectable()
export class SettingsService {
  constructor(private readonly database: DatabaseService) {}
  async updateProfile(userId: string, data: ProfileSettingsDto) {
    if (!data.displayName.trim()) throw new BadRequestException();
    try {
      new Intl.DateTimeFormat('es', { timeZone: data.timezone });
    } catch {
      throw new BadRequestException('Invalid timezone');
    }
    return this.database.withUser(userId, async (client) => {
      const zones = await client.query(
        'SELECT 1 FROM pg_timezone_names WHERE name=$1',
        [data.timezone],
      );
      if (!zones.rowCount) throw new BadRequestException('Invalid timezone');
      const result = await client.query(
        'UPDATE public.profiles SET display_name=$2, timezone=$3 WHERE id=$1 RETURNING id, display_name, timezone',
        [userId, data.displayName.trim(), data.timezone],
      );
      if (!result.rowCount) throw new NotFoundException();
      return result.rows[0];
    });
  }
  async updateWorkspace(
    userId: string,
    workspaceId: string,
    data: WorkspaceSettingsDto,
  ) {
    if (!data.name.trim()) throw new BadRequestException();
    return this.database.withUser(userId, async (client) => {
      const membership = await client.query<{ role: string }>(
        'SELECT role FROM public.workspace_members WHERE workspace_id=$1 AND user_id=$2',
        [workspaceId, userId],
      );
      if (!membership.rowCount) throw new NotFoundException();
      if (!['owner', 'admin'].includes(membership.rows[0]!.role))
        throw new ForbiddenException();
      const result = await client.query(
        'UPDATE public.workspaces SET name=$2, base_currency=$3 WHERE id=$1 RETURNING id, name, base_currency',
        [workspaceId, data.name.trim(), data.baseCurrency],
      );
      if (!result.rowCount) throw new ForbiddenException();
      return result.rows[0];
    });
  }
}
