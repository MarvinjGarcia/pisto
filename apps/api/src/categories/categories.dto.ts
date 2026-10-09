import { Transform } from 'class-transformer';
import { IsIn, IsString, IsUUID, Length, Matches } from 'class-validator';
import { ApiProperty } from '@nestjs/swagger';

export const categoryIcons = [
  'tag',
  'shopping-cart',
  'utensils',
  'car',
  'house',
  'heart',
  'briefcase-business',
  'banknote',
  'gift',
  'wallet',
];

export class UpdateCategoryDto {
  @ApiProperty({ example: 'Alimentación' })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @Length(1, 100)
  name: string;

  @ApiProperty({ example: '#18864b' })
  @IsString()
  @Matches(/^#[0-9a-fA-F]{6}$/)
  color: string;

  @ApiProperty({ enum: categoryIcons })
  @IsIn(categoryIcons)
  icon: string;
}

export class CreateCategoryDto extends UpdateCategoryDto {
  @ApiProperty({
    description: 'Stable UUID per creation attempt; reuse for retries.',
  })
  @IsUUID('4')
  operationId: string;

  @ApiProperty({ enum: ['income', 'expense'] })
  @IsIn(['income', 'expense'])
  kind: 'income' | 'expense';
}
