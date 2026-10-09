-- Canonical model: external backups are imported through an adapter.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text NOT NULL DEFAULT '',
  timezone text NOT NULL DEFAULT 'America/Tegucigalpa',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.workspaces (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 100),
  base_currency text NOT NULL DEFAULT 'HNL' CHECK (base_currency ~ '^[A-Z]{3}$'),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.workspace_members (
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('owner', 'admin', 'member', 'viewer')),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id, user_id)
);
CREATE INDEX workspace_members_user_idx ON public.workspace_members(user_id, workspace_id);

CREATE TABLE public.accounts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 100),
  currency text NOT NULL DEFAULT 'HNL' CHECK (currency ~ '^[A-Z]{3}$'),
  kind text NOT NULL DEFAULT 'cash' CHECK (kind IN ('cash', 'bank', 'credit', 'other')),
  include_in_total boolean NOT NULL DEFAULT true,
  archived_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, id),
  UNIQUE (workspace_id, id, currency)
);

CREATE TABLE public.categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  name text NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 100),
  kind text NOT NULL CHECK (kind IN ('income', 'expense')),
  color text,
  icon text,
  archived_at timestamptz,
  UNIQUE (workspace_id, id),
  UNIQUE (workspace_id, id, kind)
);

CREATE TABLE public.financial_transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  kind text NOT NULL CHECK (kind IN ('income', 'expense', 'transfer', 'opening_balance')),
  category_id uuid,
  occurred_at timestamptz NOT NULL,
  note text NOT NULL DEFAULT '',
  created_by uuid NOT NULL REFERENCES auth.users(id),
  idempotency_key uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  CHECK (kind IN ('income', 'expense') OR category_id IS NULL),
  FOREIGN KEY (workspace_id, category_id, kind)
    REFERENCES public.categories(workspace_id, id, kind),
  FOREIGN KEY (workspace_id, created_by)
    REFERENCES public.workspace_members(workspace_id, user_id),
  UNIQUE (workspace_id, id),
  UNIQUE (workspace_id, idempotency_key)
);
CREATE INDEX financial_transactions_date_idx
  ON public.financial_transactions(workspace_id, occurred_at DESC);

CREATE TABLE public.transaction_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  account_id uuid NOT NULL,
  currency text NOT NULL,
  -- Integer minor units, limited to the exact integer range supported by JS.
  amount_minor bigint NOT NULL CHECK (
    amount_minor <> 0 AND amount_minor BETWEEN -9007199254740991 AND 9007199254740991
  ),
  FOREIGN KEY (workspace_id, transaction_id)
    REFERENCES public.financial_transactions(workspace_id, id),
  FOREIGN KEY (workspace_id, account_id, currency)
    REFERENCES public.accounts(workspace_id, id, currency),
  UNIQUE (transaction_id, account_id)
);
CREATE INDEX transaction_entries_account_idx
  ON public.transaction_entries(workspace_id, account_id);

-- Deferred checks allow an entire movement and its entries to be inserted atomically.
CREATE FUNCTION private.assert_movement(p_id uuid) RETURNS void
LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
  v_kind text;
  v_count bigint;
  v_positive bigint;
  v_negative bigint;
  v_currency_count bigint;
  v_total numeric;
BEGIN
  SELECT kind INTO v_kind FROM public.financial_transactions WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RETURN; END IF;
  SELECT count(*), count(*) FILTER (WHERE amount_minor > 0),
    count(*) FILTER (WHERE amount_minor < 0), count(DISTINCT currency), sum(amount_minor)
  INTO v_count, v_positive, v_negative, v_currency_count, v_total
  FROM public.transaction_entries WHERE transaction_id = p_id;
  IF (v_kind = 'income' AND (v_count <> 1 OR v_positive <> 1))
    OR (v_kind = 'expense' AND (v_count <> 1 OR v_negative <> 1))
    OR (v_kind = 'opening_balance' AND v_count <> 1)
    OR (v_kind = 'transfer' AND (
      v_count <> 2 OR v_positive <> 1 OR v_negative <> 1
      OR (v_currency_count = 1 AND v_total <> 0)
    )) THEN
    RAISE EXCEPTION 'Invalid movement entries' USING ERRCODE = '23514';
  END IF;
END;
$$;

CREATE FUNCTION private.check_movement() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF TG_TABLE_NAME = 'financial_transactions' THEN
    PERFORM private.assert_movement(NEW.id);
  ELSE
    IF TG_OP <> 'INSERT' THEN PERFORM private.assert_movement(OLD.transaction_id); END IF;
    IF TG_OP <> 'DELETE' THEN PERFORM private.assert_movement(NEW.transaction_id); END IF;
  END IF;
  RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER movement_integrity
  AFTER INSERT OR UPDATE ON public.financial_transactions
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_movement();
CREATE CONSTRAINT TRIGGER entry_integrity
  AFTER INSERT OR UPDATE OR DELETE ON public.transaction_entries
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_movement();

-- SECURITY DEFINER avoids recursive membership policies. The caller identity
-- is always auth.uid(), never an ID supplied by a client.
CREATE FUNCTION private.is_workspace_member(p_workspace uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.workspace_members
    WHERE workspace_id = p_workspace AND user_id = (SELECT auth.uid())
  );
$$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_workspace_member(uuid) TO authenticated;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workspaces ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workspace_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_entries ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.profiles, public.workspaces, public.workspace_members,
  public.accounts, public.categories, public.financial_transactions,
  public.transaction_entries FROM anon, authenticated;
GRANT SELECT ON public.profiles, public.workspaces, public.workspace_members,
  public.accounts, public.categories, public.financial_transactions,
  public.transaction_entries TO authenticated;
GRANT UPDATE (display_name, timezone) ON public.profiles TO authenticated;

CREATE POLICY profiles_read ON public.profiles FOR SELECT TO authenticated
  USING (id = (SELECT auth.uid()));
CREATE POLICY profiles_update ON public.profiles FOR UPDATE TO authenticated
  USING (id = (SELECT auth.uid())) WITH CHECK (id = (SELECT auth.uid()));
CREATE POLICY workspaces_read ON public.workspaces FOR SELECT TO authenticated
  USING (private.is_workspace_member(id));
CREATE POLICY members_read ON public.workspace_members FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));
CREATE POLICY accounts_read ON public.accounts FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));
CREATE POLICY categories_read ON public.categories FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));
CREATE POLICY transactions_read ON public.financial_transactions FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));
CREATE POLICY entries_read ON public.transaction_entries FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));

CREATE VIEW public.account_balances WITH (security_invoker = true) AS
SELECT a.workspace_id, a.id AS account_id, a.currency,
  coalesce(sum(e.amount_minor) FILTER (WHERE t.deleted_at IS NULL), 0) AS balance_minor
FROM public.accounts a
LEFT JOIN public.transaction_entries e ON e.workspace_id = a.workspace_id AND e.account_id = a.id
LEFT JOIN public.financial_transactions t ON t.workspace_id = e.workspace_id AND t.id = e.transaction_id
GROUP BY a.workspace_id, a.id, a.currency;
REVOKE ALL ON public.account_balances FROM anon, authenticated;
GRANT SELECT ON public.account_balances TO authenticated;

-- Onboarding has no client-supplied owner ID. Runs atomically with auth signup.
CREATE FUNCTION private.on_user_created() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_workspace uuid;
BEGIN
  INSERT INTO public.profiles(id) VALUES (NEW.id);
  INSERT INTO public.workspaces(name) VALUES ('Personal') RETURNING id INTO v_workspace;
  INSERT INTO public.workspace_members(workspace_id, user_id, role)
    VALUES (v_workspace, NEW.id, 'owner');
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.on_user_created() FROM PUBLIC;
CREATE TRIGGER money_manager_user_created AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.on_user_created();

-- Also provision users that signed up before this migration.
DO $$
DECLARE v_user uuid; v_workspace uuid;
BEGIN
  FOR v_user IN SELECT u.id FROM auth.users u
    LEFT JOIN public.profiles p ON p.id = u.id WHERE p.id IS NULL
  LOOP
    INSERT INTO public.profiles(id) VALUES (v_user);
    INSERT INTO public.workspaces(name) VALUES ('Personal') RETURNING id INTO v_workspace;
    INSERT INTO public.workspace_members(workspace_id,user_id,role)
      VALUES (v_workspace,v_user,'owner');
  END LOOP;
END;
$$;
