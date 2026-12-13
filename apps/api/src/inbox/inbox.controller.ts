import {
  Body,
  Controller,
  Get,
  Headers,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { InboxService } from './inbox.service.js';
import {
  BankEmailDto,
  ConfirmPendingDto,
  PendingQueryDto,
} from './inbox.dto.js';

/** Entrada del script de Gmail: se autentica con la llave de avisos. */
@ApiTags('inbox')
@Controller('inbox')
export class InboxIngestController {
  constructor(private readonly inbox: InboxService) {}
  @ApiOperation({
    summary: 'Receive one bank notification email',
    description:
      'Authenticated with a notice key (Bearer pisto_nk_…), not a user session. The email is parsed and only the suggested movement is stored, pending confirmation.',
  })
  @Post('notices')
  @HttpCode(200)
  ingest(
    @Headers('authorization') authorization: string | undefined,
    @Body() email: BankEmailDto,
  ) {
    return this.inbox.ingest(authorization, email);
  }
}

@ApiTags('inbox')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId')
export class InboxController {
  constructor(private readonly inbox: InboxService) {}
  @Get('pending-movements')
  list(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Query() query: PendingQueryDto,
  ) {
    return this.inbox.list(req.user.id, ws, query);
  }
  @Post('pending-movements/:id/confirm')
  @HttpCode(200)
  confirm(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
    @Body() data: ConfirmPendingDto,
  ) {
    return this.inbox.confirm(req.user.id, ws, id, data);
  }
  @Post('pending-movements/:id/discard')
  @HttpCode(200)
  discard(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
  ) {
    return this.inbox.setStatus(req.user.id, ws, id, 'discarded');
  }
  @Post('pending-movements/:id/restore')
  @HttpCode(200)
  restore(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
  ) {
    return this.inbox.setStatus(req.user.id, ws, id, 'pending');
  }
  @Get('notice-keys')
  keys(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
  ) {
    return this.inbox.keys(req.user.id, ws);
  }
  @ApiOperation({ summary: 'Create a notice key; it is shown only once' })
  @Post('notice-keys')
  createKey(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
  ) {
    return this.inbox.createKey(req.user.id, ws);
  }
  @Post('notice-keys/:id/revoke')
  @HttpCode(200)
  revokeKey(
    @Req() req: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) ws: string,
    @Param('id', new ParseUUIDPipe()) id: string,
  ) {
    return this.inbox.revokeKey(req.user.id, ws, id);
  }
}
