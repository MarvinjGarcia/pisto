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
  @ApiProperty({ required: false, description: 'Target balance in minor units; creates an adjustment movement when different.' })
  @IsOptional()
  @IsString()
  @Matches(/^-?(0|[1-9]\d{0,15})$/)
  balanceMinor?: string;

  @ApiProperty({ required: false, description: 'Balance observed when editing, for conflict detection.' })
  @IsOptional()
  @IsString()
  @Matches(/^-?(0|[1-9]\d{0,15})$/)
  expectedBalanceMinor?: string;

  @ApiProperty({ required: false, description: 'Stable UUID for retrying this balance adjustment.' })
  @IsOptional()
  @IsUUID('4')
  adjustmentOperationId?: string;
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

  @ApiProperty({ enum: ['plain', 'gradient', 'rings', 'waves', 'diagonal', 'dots'], required: false })
  @IsOptional()
  @IsIn(['plain', 'gradient', 'rings', 'waves', 'diagonal', 'dots'])
  cardDesign?: 'plain' | 'gradient' | 'rings' | 'waves' | 'diagonal' | 'dots';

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
