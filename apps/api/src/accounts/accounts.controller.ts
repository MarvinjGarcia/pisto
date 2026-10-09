import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Req,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { CreateAccountDto, UpdateAccountDto } from './accounts.dto.js';
import { AccountsService } from './accounts.service.js';
import { ArchiveQueryDto, ArchiveStateDto } from '../common/archive.dto.js';

@ApiTags('accounts')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId/accounts')
export class AccountsController {
  constructor(private readonly accounts: AccountsService) {}

  @Get()
  list(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Query() query: ArchiveQueryDto,
  ) {
    return this.accounts.list(request.user.id, workspaceId, query.status);
  }

  @Post()
  create(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Body() data: CreateAccountDto,
  ) {
    return this.accounts.create(request.user.id, workspaceId, data);
  }

  @Patch(':accountId')
  update(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Param('accountId', new ParseUUIDPipe()) accountId: string,
    @Body() data: UpdateAccountDto,
  ) {
    return this.accounts.update(request.user.id, workspaceId, accountId, data);
  }
  @Patch(':accountId/archive')
  setArchived(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Param('accountId', new ParseUUIDPipe()) accountId: string,
    @Body() data: ArchiveStateDto,
  ) {
    return this.accounts.setArchived(
      request.user.id,
      workspaceId,
      accountId,
      data.archived,
    );
  }
}
