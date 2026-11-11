import { Transform } from 'class-transformer';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsISO8601,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export class MovementDto {
  @ApiProperty({ enum: ['income', 'expense', 'transfer'] })
  @IsIn(['income', 'expense', 'transfer'])
  kind: 'income' | 'expense' | 'transfer';
  @ApiProperty()
  @IsUUID()
  accountId: string;
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  categoryId?: string;
  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  destinationAccountId?: string;
  @ApiProperty({
    example: '12345',
    description: 'Positive integer minor units, serialized as a string.',
  })
  @IsString()
  @Matches(/^[1-9]\d{0,15}$/)
  amountMinor: string;
  @ApiProperty({ example: '2026-10-09T12:00:00-06:00' })
  @IsISO8601({ strict: true })
  @Matches(/T.*(?:Z|[+-]\d{2}:\d{2})$/)
  occurredAt: string;
  @ApiProperty({ example: 'Almuerzo' })
  @IsString()
  @MaxLength(1000)
  note: string;
}
export class CreateMovementDto extends MovementDto {
  @ApiProperty({
    description: 'Reuse this UUID for retries of the same creation.',
  })
  @IsUUID('4')
  operationId: string;
}
export class NoteSuggestionsQueryDto {
  @ApiProperty({ enum: ['income', 'expense', 'transfer'] })
  @IsIn(['income', 'expense', 'transfer'])
  kind: 'income' | 'expense' | 'transfer';
  @ApiPropertyOptional({
    description:
      'Category whose notes are offered. Required for income and expense; a transfer has none.',
  })
  @IsOptional()
  @IsUUID()
  categoryId?: string;
  @ApiPropertyOptional({ default: 6, minimum: 1, maximum: 20 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? Number(value) : value,
  )
  @IsInt()
  @Min(1)
  @Max(20)
  limit = 6;
}
export class MovementQueryDto {
  @IsOptional()
  @IsIn(['income', 'expense', 'transfer', 'opening_balance'])
  kind?: string;
  @IsOptional()
  @IsUUID()
  accountId?: string;
  @IsOptional()
  @IsUUID()
  categoryId?: string;
  @IsOptional()
  @IsISO8601({ strict: true })
  @Matches(/T.*(?:Z|[+-]\d{2}:\d{2})$/)
  from?: string;
  @IsOptional()
  @IsISO8601({ strict: true })
  @Matches(/T.*(?:Z|[+-]\d{2}:\d{2})$/)
  to?: string;
  @ApiPropertyOptional({
    description:
      'Text searched in the note, category and account names, ignoring case and accents.',
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @MaxLength(100)
  q?: string;
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    value === 'true' ? true : value === 'false' ? false : value,
  )
  @IsBoolean()
  includeCancelled = false;
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? Number(value) : value,
  )
  @IsInt()
  @Min(1)
  @Max(100)
  limit = 25;
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? Number(value) : value,
  )
  @IsInt()
  @Min(0)
  @Max(1000000)
  offset = 0;
}
