import { IsISO8601, IsOptional, IsUUID, Matches } from 'class-validator';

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
}
