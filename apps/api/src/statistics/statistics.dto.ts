import { IsIn, IsISO8601, IsOptional, IsUUID, Matches } from 'class-validator';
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
