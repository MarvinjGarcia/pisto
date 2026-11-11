import { Transform } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsISO8601,
  IsOptional,
  IsUUID,
  Matches,
  Max,
  Min,
} from 'class-validator';
import { GRANULARITIES, type Granularity } from './periods.js';

export class StatisticsQueryDto {
  @IsISO8601({ strict: true })
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  from!: string;

  @IsISO8601({ strict: true })
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  to!: string;

  @IsOptional()
  @IsUUID()
  accountId?: string;

  @IsOptional()
  @Matches(/^[A-Z]{3}$/)
  currency?: string;

  /** Bucket of `series`; `monthly` always stays monthly for existing clients. */
  @IsOptional()
  @IsIn(GRANULARITIES)
  granularity?: Granularity;

  /** `previous`: the range of identical length that ends the day before `from`. */
  @IsOptional()
  @IsIn(['previous'])
  compare?: 'previous';
}

/**
 * El reparto por nota de UNA categoría en un rango, con los mismos filtros que
 * `StatisticsQueryDto`. La moneda es obligatoria: no se mezclan monedas.
 */
export class CategoryNotesQueryDto {
  @IsISO8601({ strict: true })
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  from!: string;

  @IsISO8601({ strict: true })
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  to!: string;

  @IsIn(['income', 'expense'])
  kind!: 'income' | 'expense';

  @IsUUID()
  categoryId!: string;

  @Matches(/^[A-Z]{3}$/)
  currency!: string;

  @IsOptional()
  @IsUUID()
  accountId?: string;

  /** Cuántas notas con nombre se listan; el resto se agrupa en `rest`. */
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? Number(value) : value,
  )
  @IsInt()
  @Min(1)
  @Max(20)
  limit = 8;
}

export class BalanceSeriesQueryDto {
  @IsISO8601({ strict: true })
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  from!: string;

  @IsISO8601({ strict: true })
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  to!: string;

  @IsOptional()
  @IsUUID()
  accountId?: string;

  @IsOptional()
  @Matches(/^[A-Z]{3}$/)
  currency?: string;

  @IsOptional()
  @IsIn(GRANULARITIES)
  granularity?: Granularity;
}
