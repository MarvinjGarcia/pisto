import {
  Body,
  Controller,
  Param,
  ParseUUIDPipe,
  Patch,
  Req,
  UseGuards,
} from '@nestjs/common';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { ProfileSettingsDto, WorkspaceSettingsDto } from './settings.dto.js';
import { SettingsService } from './settings.service.js';
@Controller()
@UseGuards(AuthGuard)
export class SettingsController {
  constructor(private readonly settings: SettingsService) {}
  @Patch('me/settings')
  profile(
    @Req() request: AuthenticatedRequest,
    @Body() data: ProfileSettingsDto,
  ) {
    return this.settings.updateProfile(request.user.id, data);
  }
  @Patch('workspaces/:workspaceId/settings')
  workspace(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Body() data: WorkspaceSettingsDto,
  ) {
    return this.settings.updateWorkspace(request.user.id, workspaceId, data);
  }
}
