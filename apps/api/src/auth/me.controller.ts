import { Controller, Get, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { DatabaseService } from '../database/database.service.js';
import { AuthGuard, type AuthenticatedRequest } from './auth.guard.js';

@ApiTags('identity')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('me')
export class MeController {
  constructor(private readonly database: DatabaseService) {}

  @Get()
  async getMe(@Req() request: AuthenticatedRequest) {
    const identity = await this.database.getIdentity(request.user.id);
    return { user: request.user, ...identity };
  }
}
