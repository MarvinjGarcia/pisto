import { Body, Controller, Post, Req, UseGuards } from '@nestjs/common';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { CreateWorkspaceDto } from './workspaces.dto.js';
import { WorkspacesService } from './workspaces.service.js';
@Controller('workspaces')
@UseGuards(AuthGuard)
export class WorkspacesController {
  constructor(private readonly service: WorkspacesService) {}
  @Post() create(
    @Req() request: AuthenticatedRequest,
    @Body() data: CreateWorkspaceDto,
  ) {
    return this.service.create(request.user.id, data);
  }
}
