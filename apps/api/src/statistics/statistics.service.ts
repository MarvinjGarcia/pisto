import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import type { PoolClient } from 'pg';
import { DatabaseService } from '../database/database.service.js';
import {
  MAX_SUGGESTED_NOTE_LENGTH,
  fold,
} from '../transactions/transactions.service.js';
import {
  BalanceSeriesQueryDto,
  CategoryNotesQueryDto,
  StatisticsQueryDto,
} from './statistics.dto.js';
import {
  type Granularity,
  MAX_POINTS,
  inclusiveDays,
  periodEnd,
  periodStarts,
  previousRange,
} from './periods.js';

interface Filters {
  accountId?: string;
  currency?: string;
}

const MAX_RANGE_DAYS = 3660;
const DEFAULT_TIMEZONE = 'America/Tegucigalpa';

// Local-time bucket of a transaction. The three expressions are fixed text picked
// from a whitelist; request input never becomes part of the SQL.
const PERIOD_SQL: Record<Granularity, string> = {
  day: `to_char(t.occurred_at AT TIME ZONE $4, 'YYYY-MM-DD')`,
  week: `to_char(date_trunc('week', t.occurred_at AT TIME ZONE $4), 'YYYY-MM-DD')`,
  month: `to_char(date_trunc('month', t.occurred_at AT TIME ZONE $4), 'YYYY-MM-DD')`,
};

interface BucketRow {
  period: string;
  currency: string;
  kind: 'income' | 'expense';
  amount: string;
}

const flows = <T extends { income: bigint; expense: bigint }>(value: T) => ({
  ...value,
  income: value.income.toString(),
  expense: value.expense.toString(),
  net: (value.income - value.expense).toString(),
});

function checkRange(from: string, to: string) {
  const days = inclusiveDays(from, to);
  if (!Number.isFinite(days) || days < 1 || days - 1 > MAX_RANGE_DAYS)
    throw new BadRequestException('Invalid date range');
}

/** Validates the range and returns the period starts that will be reported. */
function plan(from: string, to: string, granularity: Granularity): string[] {
  checkRange(from, to);
  const starts = periodStarts(from, to, granularity);
  if (starts.length > MAX_POINTS)
    throw new BadRequestException(
      'Too many points for this granularity; choose week or month',
    );
  return starts;
}

@Injectable()
export class StatisticsService {
  constructor(private readonly database: DatabaseService) {}

  async report(userId: string, workspaceId: string, query: StatisticsQueryDto) {
    const granularity = query.granularity ?? 'month';
    const starts = plan(query.from, query.to, granularity);
    const filters: Filters = {
      accountId: query.accountId,
      currency: query.currency,
    };
    return this.database.withUser(
      userId,
      async (client) => {
        const timezone = await this.timezone(client, userId, workspaceId);
        const current = await this.aggregate(
          client,
          workspaceId,
          timezone,
          query.from,
          query.to,
          filters,
        );
        // Currencies without activity in the range stay out of the series.
        const currencies = current.totals.map((total) => total.currency).sort();
        const rows = await this.buckets(
          client,
          workspaceId,
          timezone,
          query.from,
          query.to,
          filters,
          granularity,
        );
        // `monthly` keeps its original shape for clients that predate `series`.
        const monthlyRows =
          granularity === 'month'
            ? rows
            : await this.buckets(
                client,
                workspaceId,
                timezone,
                query.from,
                query.to,
                filters,
                'month',
              );
        const monthly = this.fill(
          monthlyRows,
          currencies,
          periodStarts(query.from, query.to, 'month'),
        ).map(({ period, ...rest }) => ({
          month: period.slice(0, 7),
          ...rest,
        }));
        const previousPeriod =
          query.compare === 'previous'
            ? previousRange(query.from, query.to)
            : undefined;
        const previous = previousPeriod
          ? {
              ...previousPeriod,
              ...(await this.aggregate(
                client,
                workspaceId,
                timezone,
                previousPeriod.from,
                previousPeriod.to,
                filters,
              )),
            }
          : undefined;
        return {
          timezone,
          from: query.from,
          to: query.to,
          granularity,
          totals: current.totals,
          monthly,
          series: this.fill(rows, currencies, starts),
          categories: current.categories,
          ...(previous ? { previous } : {}),
        };
      },
      true,
    );
  }

  /**
   * Cómo se reparte una categoría entre las notas con que se anotó («Netflix»,
   * «Spotify»…), con los mismos filtros y las mismas cuentas que `report`, así
   * que `total` coincide con el importe de la categoría en ese informe.
   *
   * Las notas se agrupan sin mayúsculas ni tildes y se muestran con su grafía más
   * reciente. Solo cuentan como detalle las cortas (hasta
   * `MAX_SUGGESTED_NOTE_LENGTH`): las vacías y las frases largas se juntan en
   * `unnamed`, y las notas con nombre que no caben en `limit` en `rest`. Los
   * importes van como texto (enteros en unidades menores) para no perder
   * precisión.
   */
  async categoryNotes(
    userId: string,
    workspaceId: string,
    query: CategoryNotesQueryDto,
  ) {
    checkRange(query.from, query.to);
    return this.database.withUser(
      userId,
      async (client) => {
        const timezone = await this.timezone(client, userId, workspaceId);
        const result = await client.query<{
          folded: string | null;
          note: string;
          amount: string;
          count: number;
        }>(
          `WITH spent AS (
            SELECT regexp_replace(btrim(t.note),'\\s+',' ','g') AS note, t.occurred_at,
              abs(e.amount_minor::numeric) AS amount
            FROM public.financial_transactions t
            JOIN public.transaction_entries e ON e.transaction_id=t.id
            JOIN public.accounts a ON a.id=e.account_id
            WHERE t.workspace_id=$1 AND t.deleted_at IS NULL AND t.kind=$2
            AND t.category_id=$3::uuid
            AND t.occurred_at >= ($4::date::timestamp AT TIME ZONE $6)
            AND t.occurred_at < (($5::date + 1)::timestamp AT TIME ZONE $6)
            AND ($7::uuid IS NULL OR a.id=$7::uuid) AND a.currency=$8
          ), tagged AS (
            SELECT note, occurred_at, amount,
              CASE WHEN note<>'' AND char_length(note)<=$9 THEN ${fold('note')} END AS folded
            FROM spent
          )
          SELECT folded, (array_agg(note ORDER BY occurred_at DESC))[1] AS note,
            sum(amount)::text AS amount, count(*)::int AS count
          FROM tagged GROUP BY folded`,
          [
            workspaceId,
            query.kind,
            query.categoryId,
            query.from,
            query.to,
            timezone,
            query.accountId ?? null,
            query.currency,
            MAX_SUGGESTED_NOTE_LENGTH,
          ],
        );
        const bucket = (rows: { amount: bigint; count: number }[]) => ({
          amount: rows.reduce((sum, row) => sum + row.amount, 0n).toString(),
          count: rows.reduce((sum, row) => sum + row.count, 0),
        });
        const rows = result.rows.map((row) => ({
          folded: row.folded,
          note: row.note,
          amount: BigInt(row.amount),
          count: row.count,
        }));
        const named = rows
          .filter((row) => row.folded !== null)
          .sort(
            (a, b) =>
              (a.amount === b.amount ? 0 : a.amount > b.amount ? -1 : 1) ||
              b.count - a.count ||
              (a.folded! < b.folded! ? -1 : 1),
          );
        return {
          timezone,
          from: query.from,
          to: query.to,
          kind: query.kind,
          categoryId: query.categoryId,
          currency: query.currency,
          items: named.slice(0, query.limit).map((row) => ({
            note: row.note,
            amount: row.amount.toString(),
            count: row.count,
          })),
          unnamed: bucket(rows.filter((row) => row.folded === null)),
          rest: bucket(named.slice(query.limit)),
          total: bucket(rows),
        };
      },
      true,
    );
  }

  /**
   * Balance at the end of every period, per currency. Unlike `report`, this
   * counts every entry (opening balances and transfers included) of active
   * transactions, over the accounts that count towards the total (or the one
   * account asked for), archived ones included, as the account balance does.
   */
  async balanceSeries(
    userId: string,
    workspaceId: string,
    query: BalanceSeriesQueryDto,
  ) {
    const granularity = query.granularity ?? 'day';
    const starts = plan(query.from, query.to, granularity);
    return this.database.withUser(
      userId,
      async (client) => {
        const timezone = await this.timezone(client, userId, workspaceId);
        const result = await client.query<{
          currency: string;
          period: string | null;
          amount: string;
        }>(
          `SELECT a.currency,
        CASE WHEN t.occurred_at < ($2::date::timestamp AT TIME ZONE $4) THEN NULL
             ELSE ${PERIOD_SQL[granularity]} END AS period,
        sum(e.amount_minor)::text AS amount
        FROM public.transaction_entries e
        JOIN public.financial_transactions t ON t.id=e.transaction_id
        JOIN public.accounts a ON a.id=e.account_id
        WHERE t.workspace_id=$1 AND t.deleted_at IS NULL
        AND t.occurred_at < (($3::date + 1)::timestamp AT TIME ZONE $4)
        AND (($5::uuid IS NULL AND a.include_in_total) OR a.id=$5::uuid)
        AND ($6::text IS NULL OR a.currency=$6)
        GROUP BY a.currency, 2 ORDER BY a.currency, 2 NULLS FIRST`,
          [
            workspaceId,
            query.from,
            query.to,
            timezone,
            query.accountId ?? null,
            query.currency ?? null,
          ],
        );
        const opening = new Map<string, bigint>();
        const deltas = new Map<string, bigint>();
        const currencies = new Set<string>();
        for (const row of result.rows) {
          currencies.add(row.currency);
          if (row.period === null)
            opening.set(row.currency, BigInt(row.amount));
          else deltas.set(`${row.period}|${row.currency}`, BigInt(row.amount));
        }
        return {
          timezone,
          from: query.from,
          to: query.to,
          granularity,
          series: [...currencies].sort().map((currency) => {
            const start = opening.get(currency) ?? 0n;
            let running = start;
            return {
              currency,
              start: start.toString(),
              points: starts.map((period) => {
                running += deltas.get(`${period}|${currency}`) ?? 0n;
                const end = periodEnd(period, granularity);
                return {
                  period,
                  // The last period is cut at `to`: its balance is the one on that day.
                  end: end > query.to ? query.to : end,
                  balance: running.toString(),
                };
              }),
            };
          }),
        };
      },
      true,
    );
  }

  private async timezone(
    client: PoolClient,
    userId: string,
    workspaceId: string,
  ): Promise<string> {
    const workspace = await client.query(
      'SELECT id FROM public.workspaces WHERE id=$1',
      [workspaceId],
    );
    if (!workspace.rowCount) throw new NotFoundException();
    const profile = await client.query<{ timezone: string }>(
      'SELECT timezone FROM public.profiles WHERE id=$1',
      [userId],
    );
    return profile.rows[0]?.timezone ?? DEFAULT_TIMEZONE;
  }

  /** Totals per currency and the per-category breakdown of a date range. */
  private async aggregate(
    client: PoolClient,
    workspaceId: string,
    timezone: string,
    from: string,
    to: string,
    filters: Filters,
  ) {
    const result = await client.query<{
      currency: string;
      kind: 'income' | 'expense';
      category_id: string | null;
      category: string;
      amount: string;
      count: string;
    }>(
      `SELECT a.currency, t.kind, t.category_id, coalesce(c.name, 'Sin categoría') AS category,
        sum(abs(e.amount_minor::numeric))::text AS amount, count(*)::text AS count
        FROM public.financial_transactions t
        JOIN public.transaction_entries e ON e.transaction_id=t.id
        JOIN public.accounts a ON a.id=e.account_id
        LEFT JOIN public.categories c ON c.id=t.category_id
        WHERE t.workspace_id=$1 AND t.deleted_at IS NULL AND t.kind IN ('income','expense')
        AND t.occurred_at >= ($2::date::timestamp AT TIME ZONE $4)
        AND t.occurred_at < (($3::date + 1)::timestamp AT TIME ZONE $4)
        AND ($5::uuid IS NULL OR a.id=$5::uuid) AND ($6::text IS NULL OR a.currency=$6)
        GROUP BY a.currency, t.kind, t.category_id, c.name ORDER BY a.currency, t.kind, category`,
      [
        workspaceId,
        from,
        to,
        timezone,
        filters.accountId ?? null,
        filters.currency ?? null,
      ],
    );
    const totals = new Map<
      string,
      { currency: string; income: bigint; expense: bigint; count: number }
    >();
    const categories: {
      currency: string;
      kind: string;
      id: string | null;
      name: string;
      amount: string;
      count: number;
    }[] = [];
    for (const row of result.rows) {
      const amount = BigInt(row.amount);
      const total = totals.get(row.currency) ?? {
        currency: row.currency,
        income: 0n,
        expense: 0n,
        count: 0,
      };
      total[row.kind] += amount;
      total.count += Number(row.count);
      totals.set(row.currency, total);
      categories.push({
        currency: row.currency,
        kind: row.kind,
        id: row.category_id,
        name: row.category,
        amount: amount.toString(),
        count: Number(row.count),
      });
    }
    return { totals: [...totals.values()].map(flows), categories };
  }

  /** Income and expense per local period, currency and kind. */
  private async buckets(
    client: PoolClient,
    workspaceId: string,
    timezone: string,
    from: string,
    to: string,
    filters: Filters,
    granularity: Granularity,
  ): Promise<BucketRow[]> {
    const result = await client.query<BucketRow>(
      `SELECT ${PERIOD_SQL[granularity]} AS period, a.currency, t.kind,
        sum(abs(e.amount_minor::numeric))::text AS amount
        FROM public.financial_transactions t
        JOIN public.transaction_entries e ON e.transaction_id=t.id
        JOIN public.accounts a ON a.id=e.account_id
        WHERE t.workspace_id=$1 AND t.deleted_at IS NULL AND t.kind IN ('income','expense')
        AND t.occurred_at >= ($2::date::timestamp AT TIME ZONE $4)
        AND t.occurred_at < (($3::date + 1)::timestamp AT TIME ZONE $4)
        AND ($5::uuid IS NULL OR a.id=$5::uuid) AND ($6::text IS NULL OR a.currency=$6)
        GROUP BY 1, 2, 3`,
      [
        workspaceId,
        from,
        to,
        timezone,
        filters.accountId ?? null,
        filters.currency ?? null,
      ],
    );
    return result.rows;
  }

  /** One entry per period and currency; quiet periods appear as zero, not as a gap. */
  private fill(rows: BucketRow[], currencies: string[], starts: string[]) {
    const sums = new Map<string, { income: bigint; expense: bigint }>();
    for (const row of rows) {
      const key = `${row.period}|${row.currency}`;
      const sum = sums.get(key) ?? { income: 0n, expense: 0n };
      sum[row.kind] += BigInt(row.amount);
      sums.set(key, sum);
    }
    return starts.flatMap((period) =>
      currencies.map((currency) => ({
        period,
        currency,
        ...flows(
          sums.get(`${period}|${currency}`) ?? { income: 0n, expense: 0n },
        ),
      })),
    );
  }
}
