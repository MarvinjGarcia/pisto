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
import { CategoriesService } from './categories.service.js';
import { CreateCategoryDto, UpdateCategoryDto } from './categories.dto.js';
import { ArchiveQueryDto, ArchiveStateDto } from '../common/archive.dto.js';

@ApiTags('categories')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('workspaces/:workspaceId/categories')
export class CategoriesController {
  constructor(private readonly categories: CategoriesService) {}
  @Get()
  list(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Query() query: ArchiveQueryDto,
  ) {
    return this.categories.list(request.user.id, workspaceId, query.status);
  }
  @Post()
  create(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Body() data: CreateCategoryDto,
  ) {
    return this.categories.create(request.user.id, workspaceId, data);
  }
  @Patch(':categoryId')
  update(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Param('categoryId', new ParseUUIDPipe()) categoryId: string,
    @Body() data: UpdateCategoryDto,
  ) {
    return this.categories.update(
      request.user.id,
      workspaceId,
      categoryId,
      data,
    );
  }
  @Patch(':categoryId/archive')
  setArchived(
    @Req() request: AuthenticatedRequest,
    @Param('workspaceId', new ParseUUIDPipe()) workspaceId: string,
    @Param('categoryId', new ParseUUIDPipe()) categoryId: string,
    @Body() data: ArchiveStateDto,
  ) {
    return this.categories.setArchived(
      request.user.id,
      workspaceId,
      categoryId,
      data.archived,
    );
  }
}
