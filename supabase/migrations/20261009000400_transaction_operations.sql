ALTER TABLE public.financial_transactions ADD COLUMN request_payload jsonb;
ALTER TABLE public.financial_transactions ADD COLUMN deleted_by uuid REFERENCES auth.users(id);

CREATE TABLE public.transaction_revisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL,
  transaction_id uuid NOT NULL,
  actor_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('edit','cancel')),
  snapshot jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY(workspace_id,transaction_id) REFERENCES public.financial_transactions(workspace_id,id),
  FOREIGN KEY(workspace_id,actor_id) REFERENCES public.workspace_members(workspace_id,user_id)
);
CREATE INDEX transaction_revisions_transaction_idx ON public.transaction_revisions(workspace_id,transaction_id,created_at);
ALTER TABLE public.transaction_revisions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.transaction_revisions FROM anon, authenticated;
GRANT SELECT ON public.transaction_revisions TO authenticated;
CREATE POLICY revisions_read ON public.transaction_revisions FOR SELECT TO authenticated
  USING(private.is_workspace_member(workspace_id));

CREATE FUNCTION private.record_transaction_revision(p_workspace uuid,p_id uuid,p_action text)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
  INSERT INTO public.transaction_revisions(workspace_id,transaction_id,actor_id,action,snapshot)
  SELECT p_workspace,p_id,auth.uid(),p_action,
    to_jsonb(t) || jsonb_build_object('entries',(
      SELECT jsonb_agg(jsonb_build_object('account_id',e.account_id,'currency',e.currency,'amount_minor',e.amount_minor::text) ORDER BY e.account_id)
      FROM public.transaction_entries e WHERE e.workspace_id=p_workspace AND e.transaction_id=p_id))
  FROM public.financial_transactions t WHERE t.workspace_id=p_workspace AND t.id=p_id;
$$;
REVOKE ALL ON FUNCTION private.record_transaction_revision(uuid,uuid,text) FROM PUBLIC,anon,authenticated;

CREATE FUNCTION private.save_transaction(
  p_workspace uuid,p_id uuid,p_kind text,p_account uuid,p_category uuid,p_destination uuid,
  p_amount bigint,p_occurred timestamptz,p_note text,p_update boolean
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET timezone='UTC' AS $$
DECLARE v_existing public.financial_transactions; v_currency text; v_destination_currency text; v_payload jsonb; v_signed bigint;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace
    AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_id IS NULL OR p_update IS NULL OR p_kind IS NULL OR p_kind NOT IN ('income','expense','transfer')
    OR p_amount IS NULL OR p_amount NOT BETWEEN 1 AND 9007199254740991
    OR p_occurred IS NULL OR NOT isfinite(p_occurred) OR p_occurred < '1900-01-01'::timestamptz OR p_occurred >= '2101-01-01'::timestamptz
    OR p_note IS NULL OR length(p_note)>1000 THEN
    RAISE EXCEPTION 'Invalid movement data' USING ERRCODE='22023';
  END IF;
  v_payload := jsonb_build_object('kind',p_kind,'account',p_account,'category',p_category,
    'destination',p_destination,'amount',p_amount::text,'occurred',p_occurred,'note',p_note);
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text,0));
  IF NOT p_update THEN
    SELECT * INTO v_existing FROM public.financial_transactions WHERE workspace_id=p_workspace AND idempotency_key=p_id FOR UPDATE;
    IF FOUND THEN
      IF v_existing.request_payload=v_payload AND v_existing.created_by=auth.uid() THEN RETURN v_existing.id; END IF;
      RAISE EXCEPTION 'Movement operation conflict' USING ERRCODE='23505';
    END IF;
  ELSE
    SELECT * INTO v_existing FROM public.financial_transactions WHERE workspace_id=p_workspace AND id=p_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Movement not found' USING ERRCODE='P0002'; END IF;
    IF v_existing.deleted_at IS NOT NULL THEN RAISE EXCEPTION 'Cancelled movement' USING ERRCODE='23505'; END IF;
    IF v_existing.kind<>p_kind OR v_existing.kind='opening_balance' THEN
      RAISE EXCEPTION 'Movement kind is immutable' USING ERRCODE='22023';
    END IF;
  END IF;
  SELECT currency INTO v_currency FROM public.accounts WHERE workspace_id=p_workspace AND id=p_account AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid source account' USING ERRCODE='22023'; END IF;
  IF p_kind='transfer' THEN
    IF p_category IS NOT NULL OR p_destination IS NULL OR p_destination=p_account THEN
      RAISE EXCEPTION 'Invalid transfer' USING ERRCODE='22023';
    END IF;
    SELECT currency INTO v_destination_currency FROM public.accounts WHERE workspace_id=p_workspace AND id=p_destination AND archived_at IS NULL;
    IF NOT FOUND OR v_destination_currency<>v_currency THEN RAISE EXCEPTION 'Transfer currencies must match' USING ERRCODE='22023'; END IF;
  ELSE
    IF p_destination IS NOT NULL OR NOT EXISTS(SELECT 1 FROM public.categories
      WHERE workspace_id=p_workspace AND id=p_category AND kind=p_kind AND archived_at IS NULL) THEN
      RAISE EXCEPTION 'Invalid movement category' USING ERRCODE='22023';
    END IF;
  END IF;
  v_signed := CASE WHEN p_kind='income' THEN p_amount ELSE -p_amount END;
  IF p_update THEN
    IF v_existing.category_id IS NOT DISTINCT FROM p_category AND v_existing.occurred_at=p_occurred AND v_existing.note=p_note
      AND (SELECT count(*) FROM public.transaction_entries WHERE transaction_id=p_id) = (CASE WHEN p_kind='transfer' THEN 2 ELSE 1 END)
      AND EXISTS(SELECT 1 FROM public.transaction_entries WHERE transaction_id=p_id AND account_id=p_account AND amount_minor=v_signed)
      AND (p_kind<>'transfer' OR EXISTS(SELECT 1 FROM public.transaction_entries WHERE transaction_id=p_id AND account_id=p_destination AND amount_minor=p_amount)) THEN RETURN p_id; END IF;
    PERFORM private.record_transaction_revision(p_workspace,p_id,'edit');
    DELETE FROM public.transaction_entries WHERE workspace_id=p_workspace AND transaction_id=p_id;
    UPDATE public.financial_transactions SET category_id=p_category,occurred_at=p_occurred,note=p_note WHERE id=p_id AND workspace_id=p_workspace;
  ELSE
    INSERT INTO public.financial_transactions(id,workspace_id,kind,category_id,occurred_at,note,created_by,idempotency_key,request_payload)
      VALUES(p_id,p_workspace,p_kind,p_category,p_occurred,p_note,auth.uid(),p_id,v_payload);
  END IF;
  INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
    VALUES(p_workspace,p_id,p_account,v_currency,v_signed);
  IF p_kind='transfer' THEN
    INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      VALUES(p_workspace,p_id,p_destination,v_currency,p_amount);
  END IF;
  RETURN p_id;
END;
$$;

CREATE FUNCTION private.cancel_transaction(p_workspace uuid,p_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_existing public.financial_transactions;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace
    AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text,0));
  SELECT * INTO v_existing FROM public.financial_transactions WHERE workspace_id=p_workspace AND id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Movement not found' USING ERRCODE='P0002'; END IF;
  IF v_existing.kind='opening_balance' THEN RAISE EXCEPTION 'Opening balance is immutable' USING ERRCODE='22023'; END IF;
  IF v_existing.deleted_at IS NULL THEN
    PERFORM private.record_transaction_revision(p_workspace,p_id,'cancel');
    UPDATE public.financial_transactions SET deleted_at=now(),deleted_by=auth.uid() WHERE workspace_id=p_workspace AND id=p_id;
  END IF;
  RETURN p_id;
END;
$$;
REVOKE ALL ON FUNCTION private.save_transaction(uuid,uuid,text,uuid,uuid,uuid,bigint,timestamptz,text,boolean) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION private.cancel_transaction(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.save_transaction(uuid,uuid,text,uuid,uuid,uuid,bigint,timestamptz,text,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION private.cancel_transaction(uuid,uuid) TO authenticated;
