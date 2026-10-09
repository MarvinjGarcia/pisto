import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DatabaseService } from '../database/database.service.js';
import { StatisticsQueryDto } from './statistics.dto.js';

@Injectable()
export class StatisticsService {
  constructor(private readonly database: DatabaseService) {}

  async report(userId: string, workspaceId: string, query: StatisticsQueryDto) {
    const days = (Date.parse(query.to) - Date.parse(query.from)) / 86400000;
    if (!Number.isFinite(days) || days < 0 || days > 3660)
      throw new BadRequestException('Invalid date range');
    return this.database.withUser(
      userId,
      async (client) => {
        const workspace = await client.query(
          'SELECT id FROM public.workspaces WHERE id=$1',
          [workspaceId],
        );
        if (!workspace.rowCount) throw new NotFoundException();
        const profile = await client.query<{ timezone: string }>(
          'SELECT timezone FROM public.profiles WHERE id=$1',
          [userId],
        );
        const timezone = profile.rows[0]?.timezone ?? 'America/Tegucigalpa';
        const result = await client.query<{
          month: string;
          currency: string;
          kind: 'income' | 'expense';
          category_id: string | null;
          category: string;
          amount: string;
          count: string;
        }>(
          `SELECT to_char(t.occurred_at AT TIME ZONE $4, 'YYYY-MM') AS month,
        a.currency, t.kind, t.category_id, coalesce(c.name, 'Sin categoría') AS category,
        sum(abs(e.amount_minor::numeric))::text AS amount, count(*)::text AS count
        FROM public.financial_transactions t
        JOIN public.transaction_entries e ON e.transaction_id=t.id
        JOIN public.accounts a ON a.id=e.account_id
        LEFT JOIN public.categories c ON c.id=t.category_id
        WHERE t.workspace_id=$1 AND t.deleted_at IS NULL AND t.kind IN ('income','expense')
        AND t.occurred_at >= ($2::date::timestamp AT TIME ZONE $4)
        AND t.occurred_at < (($3::date + 1)::timestamp AT TIME ZONE $4)
        AND ($5::uuid IS NULL OR a.id=$5::uuid) AND ($6::text IS NULL OR a.currency=$6)
        GROUP BY month, a.currency, t.kind, t.category_id, c.name ORDER BY month, a.currency, t.kind, category`,
          [
            workspaceId,
            query.from,
            query.to,
            timezone,
            query.accountId ?? null,
            query.currency ?? null,
          ],
        );
        const totals = new Map<
          string,
          { currency: string; income: bigint; expense: bigint; count: number }
        >();
        const monthly = new Map<
          string,
          { month: string; currency: string; income: bigint; expense: bigint }
        >();
        const categories = new Map<
          string,
          {
            currency: string;
            kind: string;
            id: string | null;
            name: string;
            amount: bigint;
            count: number;
          }
        >();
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
          const monthKey = `${row.month}:${row.currency}`;
          const month = monthly.get(monthKey) ?? {
            month: row.month,
            currency: row.currency,
            income: 0n,
            expense: 0n,
          };
          month[row.kind] += amount;
          monthly.set(monthKey, month);
          const categoryKey = `${row.currency}:${row.kind}:${row.category_id}`;
          const category = categories.get(categoryKey) ?? {
            currency: row.currency,
            kind: row.kind,
            id: row.category_id,
            name: row.category,
            amount: 0n,
            count: 0,
          };
          category.amount += amount;
          category.count += Number(row.count);
          categories.set(categoryKey, category);
        }
        // Include quiet months so a gap is shown as zero, not hidden by the chart.
        for (const currency of totals.keys()) {
          const date = new Date(`${query.from.slice(0, 7)}-01T00:00:00Z`);
          const last = query.to.slice(0, 7);
          while (date.toISOString().slice(0, 7) <= last) {
            const month = date.toISOString().slice(0, 7);
            const key = `${month}:${currency}`;
            if (!monthly.has(key))
              monthly.set(key, { month, currency, income: 0n, expense: 0n });
            date.setUTCMonth(date.getUTCMonth() + 1);
          }
        }
        const serialize = <T extends { income: bigint; expense: bigint }>(
          value: T,
        ) => ({
          ...value,
          income: value.income.toString(),
          expense: value.expense.toString(),
          net: (value.income - value.expense).toString(),
        });
        return {
          timezone,
          from: query.from,
          to: query.to,
          totals: [...totals.values()].map(serialize),
          monthly: [...monthly.values()]
            .sort(
              (a, b) =>
                a.month.localeCompare(b.month) ||
                a.currency.localeCompare(b.currency),
            )
            .map(serialize),
          categories: [...categories.values()].map((value) => ({
            ...value,
            amount: value.amount.toString(),
          })),
        };
      },
      true,
    );
  }
}
