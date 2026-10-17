-- Accounts can be recognized independently from their semantic type. Existing
-- rows keep using the type defaults until a custom icon/color is saved.
ALTER TABLE public.accounts
  ADD COLUMN color text,
  ADD COLUMN icon text;

ALTER TABLE public.accounts DROP CONSTRAINT accounts_kind_check;
ALTER TABLE public.accounts ADD CONSTRAINT accounts_kind_check
  CHECK (kind IN ('cash','bank','cooperative','credit','other'));
ALTER TABLE public.accounts ADD CONSTRAINT accounts_color_check
  CHECK (color IS NULL OR color ~ '^#[0-9a-fA-F]{6}$');
ALTER TABLE public.accounts ADD CONSTRAINT accounts_icon_check
  CHECK (icon IS NULL OR (length(icon) <= 40 AND icon ~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$'));

CREATE FUNCTION private.create_account(
  p_workspace uuid, p_id uuid, p_name text, p_kind text,
  p_currency text, p_opening bigint, p_include boolean,
  p_color text, p_icon text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_user uuid := auth.uid(); v_existing public.accounts; v_opening bigint;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members
    WHERE workspace_id=p_workspace AND user_id=v_user AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_id IS NULL OR p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100
    OR p_kind IS NULL OR p_kind NOT IN ('cash','bank','cooperative','credit','other')
    OR p_currency IS NULL OR p_currency NOT IN ('HNL','USD','EUR')
    OR p_include IS NULL OR p_opening IS NULL
    OR p_opening NOT BETWEEN -9007199254740991 AND 9007199254740991
    OR (p_color IS NOT NULL AND p_color !~ '^#[0-9a-fA-F]{6}$')
    OR (p_icon IS NOT NULL AND (length(p_icon)>40 OR p_icon !~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$')) THEN
    RAISE EXCEPTION 'Invalid account data' USING ERRCODE='22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text, 0));
  SELECT * INTO v_existing FROM public.accounts WHERE id=p_id;
  IF FOUND THEN
    SELECT coalesce(sum(e.amount_minor),0)::bigint INTO v_opening
      FROM public.financial_transactions t JOIN public.transaction_entries e ON e.transaction_id=t.id
      WHERE t.workspace_id=p_workspace AND t.idempotency_key=p_id AND t.kind='opening_balance';
    IF v_existing.workspace_id=p_workspace AND v_existing.name=trim(p_name)
      AND v_existing.kind=p_kind AND v_existing.currency=p_currency
      AND v_existing.include_in_total=p_include AND v_opening=p_opening
      AND v_existing.color IS NOT DISTINCT FROM lower(p_color)
      AND v_existing.icon IS NOT DISTINCT FROM p_icon THEN RETURN p_id; END IF;
    RAISE EXCEPTION 'Account operation conflict' USING ERRCODE='23505';
  END IF;
  INSERT INTO public.accounts(id,workspace_id,name,kind,currency,include_in_total,color,icon)
    VALUES(p_id,p_workspace,trim(p_name),p_kind,p_currency,p_include,lower(p_color),p_icon);
  IF p_opening <> 0 THEN
    INSERT INTO public.financial_transactions(id,workspace_id,kind,occurred_at,note,created_by,idempotency_key)
      VALUES(p_id,p_workspace,'opening_balance',now(),'Saldo inicial',v_user,p_id);
    INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      VALUES(p_workspace,p_id,p_id,p_currency,p_opening);
  END IF;
  RETURN p_id;
END;
$$;

CREATE FUNCTION private.update_account(
  p_workspace uuid, p_id uuid, p_name text, p_kind text, p_include boolean,
  p_color text, p_icon text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members
    WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100
    OR p_kind IS NULL OR p_kind NOT IN ('cash','bank','cooperative','credit','other') OR p_include IS NULL
    OR (p_color IS NOT NULL AND p_color !~ '^#[0-9a-fA-F]{6}$')
    OR (p_icon IS NOT NULL AND (length(p_icon)>40 OR p_icon !~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$')) THEN
    RAISE EXCEPTION 'Invalid account data' USING ERRCODE='22023';
  END IF;
  UPDATE public.accounts SET name=trim(p_name),kind=p_kind,include_in_total=p_include,
    color=coalesce(lower(p_color),color),icon=coalesce(p_icon,icon)
    WHERE id=p_id AND workspace_id=p_workspace AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'Account not found' USING ERRCODE='P0002'; END IF;
  RETURN p_id;
END;
$$;

REVOKE ALL ON FUNCTION private.create_account(uuid,uuid,text,text,text,bigint,boolean,text,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.update_account(uuid,uuid,text,text,boolean,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.create_account(uuid,uuid,text,text,text,bigint,boolean,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.update_account(uuid,uuid,text,text,boolean,text,text) TO authenticated;
