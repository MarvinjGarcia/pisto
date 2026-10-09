import {
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { StatisticsQueryDto } from './statistics.dto.js';
import { StatisticsService } from './statistics.service.js';

@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId/statistics')
export class StatisticsController {
  constructor(private readonly statistics: StatisticsService) {}
  @Get()
  report(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Query() query: StatisticsQueryDto,
  ) {
    return this.statistics.report(request.user.id, workspaceId, query);
  }
}
