// Evaluate RLS once per source row, before joining. In particular, avoid the
// account_balances view's nested outer joins when a freshly imported workspace
// has not yet been analyzed by PostgreSQL's autovacuum worker.
export const accountQuery = `WITH live_transactions AS MATERIALIZED (
  SELECT id FROM public.financial_transactions
  WHERE workspace_id=$1 AND deleted_at IS NULL
), workspace_entries AS MATERIALIZED (
  SELECT account_id,transaction_id,amount_minor FROM public.transaction_entries
  WHERE workspace_id=$1
), balances AS (
  SELECT e.account_id,sum(e.amount_minor) AS balance_minor
  FROM workspace_entries e JOIN live_transactions t ON t.id=e.transaction_id
  GROUP BY e.account_id
)
SELECT a.id,a.workspace_id,a.name,a.kind,a.currency,a.color,a.icon,a.card_design,a.include_in_total,a.archived_at,a.created_at,
  coalesce(b.balance_minor,0)::text AS balance_minor
FROM public.accounts a LEFT JOIN balances b ON b.account_id=a.id
WHERE a.workspace_id=$1`;
