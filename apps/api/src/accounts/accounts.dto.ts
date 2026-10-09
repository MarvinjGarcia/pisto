import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsString,
  IsUUID,
  Length,
  Matches,
} from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';

export class UpdateAccountDto {
  @ApiProperty({ example: 'Efectivo' })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @Length(1, 100)
  name: string;

  @ApiProperty({ enum: ['cash', 'bank', 'credit', 'other'] })
  @IsIn(['cash', 'bank', 'credit', 'other'])
  kind: 'cash' | 'bank' | 'credit' | 'other';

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
