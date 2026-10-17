import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsOptional,
  IsString,
  IsUUID,
  Length,
  Matches,
} from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';
import { categoryIcons } from '../categories/icon-catalog.js';

export class UpdateAccountDto {
  @ApiProperty({ example: 'Efectivo' })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @Length(1, 100)
  name: string;

  @ApiProperty({ enum: ['cash', 'bank', 'cooperative', 'credit', 'other'] })
  @IsIn(['cash', 'bank', 'cooperative', 'credit', 'other'])
  kind: 'cash' | 'bank' | 'cooperative' | 'credit' | 'other';

  @ApiProperty({ example: '#2b7c86', required: false })
  @IsOptional()
  @IsString()
  @Matches(/^#[0-9a-fA-F]{6}$/)
  color?: string;

  @ApiProperty({ enum: [...categoryIcons], required: false })
  @IsOptional()
  @IsIn(categoryIcons)
  icon?: string;

  @ApiProperty()
  @IsBoolean()
  includeInTotal: boolean;
}

export class CreateAccountDto extends UpdateAccountDto {
  @ApiProperty({
    description: 'Stable UUID per creation attempt; reuse for retries.',
  })
  @IsUUID('4')
  operationId: string;

  @ApiProperty({ enum: ['HNL', 'USD', 'EUR'] })
  @IsIn(['HNL', 'USD', 'EUR'])
  currency: 'HNL' | 'USD' | 'EUR';

  @ApiProperty({
    example: '125050',
    description: 'Signed integer minor units, as a string. 125050 = 1250.50.',
  })
  @IsString()
  @Matches(/^-?(0|[1-9]\d{0,15})$/)
  openingBalanceMinor: string;
}
