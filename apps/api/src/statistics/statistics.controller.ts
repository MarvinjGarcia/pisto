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
import {
  BalanceSeriesQueryDto,
  CategoryNotesQueryDto,
  StatisticsQueryDto,
} from './statistics.dto.js';
import { StatisticsService } from './statistics.service.js';

@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId')
export class StatisticsController {
  constructor(private readonly statistics: StatisticsService) {}
  @Get('statistics')
  report(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Query() query: StatisticsQueryDto,
  ) {
    return this.statistics.report(request.user.id, workspaceId, query);
  }

  @Get('statistics/category-notes')
  categoryNotes(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Query() query: CategoryNotesQueryDto,
  ) {
    return this.statistics.categoryNotes(request.user.id, workspaceId, query);
  }

  @Get('balance-series')
  balanceSeries(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Query() query: BalanceSeriesQueryDto,
  ) {
    return this.statistics.balanceSeries(request.user.id, workspaceId, query);
  }
}
