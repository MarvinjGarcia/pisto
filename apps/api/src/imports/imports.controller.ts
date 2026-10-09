import {
  Body,
  Controller,
  Param,
  ParseUUIDPipe,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { AuthGuard, type AuthenticatedRequest } from '../auth/auth.guard.js';
import { PreviewImportDto, ConfirmImportDto } from './imports.dto.js';
import { ImportsService } from './imports.service.js';
@ApiTags('imports')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId/imports')
export class ImportsController {
  constructor(private readonly imports: ImportsService) {}
  @Post('preview') preview(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspace: string,
    @Body() data: PreviewImportDto,
  ) {
    return this.imports.preview(request.user.id, workspace, data);
  }
  @Post('confirm') confirm(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspace: string,
    @Body() data: ConfirmImportDto,
  ) {
    return this.imports.confirm(request.user.id, workspace, data);
  }
}
