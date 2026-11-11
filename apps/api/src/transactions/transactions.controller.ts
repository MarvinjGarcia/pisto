import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { TransactionsService } from './transactions.service.js';
import {
  CreateMovementDto,
  MovementDto,
  MovementQueryDto,
  NoteSuggestionsQueryDto,
} from './transactions.dto.js';

@ApiTags('transactions')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId/transactions')
export class TransactionsController {
  constructor(private readonly transactions: TransactionsService) {}
  @Get()
  list(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Query() query: MovementQueryDto,
  ) {
    return this.transactions.list(req.user.id, ws, query);
  }
  @ApiOperation({
    summary: 'Notes already used for a kind of movement and category',
    description:
      'Read-only. The short notes (up to 24 characters) written on active movements of this category, grouped ignoring case and accents, most used first. Clients offer them as one-tap suggestions when writing a note.',
  })
  @Get('note-suggestions')
  noteSuggestions(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Query() query: NoteSuggestionsQueryDto,
  ) {
    return this.transactions.noteSuggestions(req.user.id, ws, query);
  }
  @Post()
  create(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Body() data: CreateMovementDto,
  ) {
    return this.transactions.create(req.user.id, ws, data);
  }
  @Patch(':id')
  update(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
    @Body() data: MovementDto,
  ) {
    return this.transactions.update(req.user.id, ws, id, data);
  }
  @Post(':id/cancel')
  cancel(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
  ) {
    return this.transactions.cancel(req.user.id, ws, id);
  }
  @Post(':id/restore')
  restore(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
  ) {
    return this.transactions.restore(req.user.id, ws, id);
  }
  @Get(':id/revisions')
  revisions(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
  ) {
    return this.transactions.revisions(req.user.id, ws, id);
  }
}
