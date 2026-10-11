import { Transform } from 'class-transformer';
import { IsBoolean, IsIn, IsString, IsUUID, Length } from 'class-validator';
export class CreateWorkspaceDto {
  @IsUUID('4') operationId: string;
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @Length(1, 100)
  name: string;
  @IsIn(['HNL', 'USD', 'EUR']) baseCurrency: string;
  @IsBoolean() defaultCategories: boolean;
}
