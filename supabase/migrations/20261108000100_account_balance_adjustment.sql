-- Changing a current balance records the difference as an ordinary income or expense.
-- The operation UUID makes a retry safe even if the first HTTP response was lost.
CREATE FUNCTION private.update_account_with_balance(
  p_workspace uuid, p_id uuid, p_name text, p_kind text, p_include boolean,
  p_color text, p_icon text, p_target bigint, p_expected bigint, p_operation uuid
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
  v_account public.accounts;
  v_current numeric;
  v_delta numeric;
  v_existing public.financial_transactions;
  v_payload jsonb;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members
    WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_target IS NULL OR p_expected IS NULL OR p_operation IS NULL
    OR p_target NOT BETWEEN -9007199254740991 AND 9007199254740991
    OR p_expected NOT BETWEEN -9007199254740991 AND 9007199254740991 THEN
    RAISE EXCEPTION 'Invalid balance adjustment' USING ERRCODE='22023';
  END IF;
  v_payload := jsonb_build_object('account',p_id,'target',p_target::text,
    'expected',p_expected::text,'name',p_name,'kind',p_kind,'include',p_include,
    'color',p_color,'icon',p_icon);
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_operation::text,0));
  SELECT * INTO v_existing FROM public.financial_transactions
    WHERE workspace_id=p_workspace AND idempotency_key=p_operation;
  IF FOUND THEN
    IF v_existing.created_by=auth.uid() AND v_existing.request_payload=v_payload THEN
      RETURN p_id;
    END IF;
    RAISE EXCEPTION 'Balance adjustment operation conflict' USING ERRCODE='P0003';
  END IF;
  -- The existing account function enforces workspace write access and validates metadata.
  PERFORM private.update_account(p_workspace,p_id,p_name,p_kind,p_include,p_color,p_icon);
  SELECT * INTO v_account FROM public.accounts
    WHERE workspace_id=p_workspace AND id=p_id FOR UPDATE;
  SELECT balance_minor INTO v_current FROM public.account_balances
    WHERE workspace_id=p_workspace AND account_id=p_id;
  IF v_current IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'Account balance changed' USING ERRCODE='P0003';
  END IF;
  v_delta := p_target::numeric - v_current;
  IF v_delta <> 0 THEN
    IF abs(v_delta) > 9007199254740991 THEN
      RAISE EXCEPTION 'Balance adjustment exceeds supported range' USING ERRCODE='22023';
    END IF;
    INSERT INTO public.financial_transactions
      (id,workspace_id,kind,occurred_at,note,created_by,idempotency_key,request_payload)
    VALUES (p_operation,p_workspace,CASE WHEN v_delta>0 THEN 'income' ELSE 'expense' END,
      now(),'Ajuste de saldo',auth.uid(),p_operation,v_payload);
    INSERT INTO public.transaction_entries
      (workspace_id,transaction_id,account_id,currency,amount_minor)
    VALUES (p_workspace,p_operation,p_id,v_account.currency,v_delta::bigint);
  END IF;
  RETURN p_id;
END;
$$;

REVOKE ALL ON FUNCTION private.update_account_with_balance(uuid,uuid,text,text,boolean,text,text,bigint,bigint,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.update_account_with_balance(uuid,uuid,text,text,boolean,text,text,bigint,bigint,uuid) TO authenticated;
