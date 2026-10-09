import { ApiPropertyOptional, ApiProperty } from '@nestjs/swagger';
import { IsBoolean, IsIn } from 'class-validator';
export class ArchiveQueryDto {
  @ApiPropertyOptional({
    enum: ['active', 'archived', 'all'],
    default: 'active',
  })
  @IsIn(['active', 'archived', 'all'])
  status: 'active' | 'archived' | 'all' = 'active';
}
export class ArchiveStateDto {
  @ApiProperty()
  @IsBoolean()
  archived!: boolean;
}
