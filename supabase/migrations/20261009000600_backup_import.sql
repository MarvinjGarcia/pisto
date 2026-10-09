CREATE TABLE public.import_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  source text NOT NULL DEFAULT 'money_manager',
  source_hash text NOT NULL CHECK(source_hash ~ '^[a-f0-9]{64}$'),
  date_offset text NOT NULL CHECK(date_offset IN ('-06:00','+00:00')),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(user_id,source_hash), UNIQUE(workspace_id,id)
);
CREATE TABLE public.import_references (
  run_id uuid NOT NULL REFERENCES public.import_runs(id),
  entity_type text NOT NULL CHECK(entity_type IN ('account','category','movement')),
  external_id text NOT NULL CHECK(length(external_id) BETWEEN 1 AND 220),
  internal_id uuid NOT NULL,
  PRIMARY KEY(run_id,entity_type,external_id)
);
ALTER TABLE public.import_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.import_references ENABLE ROW LEVEL SECURITY;
CREATE POLICY import_runs_read ON public.import_runs FOR SELECT TO authenticated USING(private.is_workspace_member(workspace_id));
CREATE POLICY import_references_read ON public.import_references FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.import_runs r WHERE r.id=run_id));
REVOKE ALL ON public.import_runs,public.import_references FROM anon,authenticated;
GRANT SELECT ON public.import_runs,public.import_references TO authenticated;

CREATE FUNCTION private.import_money_manager(p_context uuid,p_workspace uuid,p_name text,p_hash text,p_offset text,p_accounts jsonb,p_categories jsonb,p_movements jsonb) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_run uuid; v_existing public.import_runs; a jsonb; c jsonb; m jsonb; v_currency text; v_target text; v_amount bigint; v_id uuid; v_open bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_context AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Write access denied' USING ERRCODE='42501';
  END IF;
  IF p_hash IS NULL OR p_hash !~ '^[a-f0-9]{64}$' OR p_offset IS NULL OR p_offset NOT IN ('-06:00','+00:00') OR p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Invalid import' USING ERRCODE='22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(auth.uid()::text||p_hash,0));
  SELECT * INTO v_existing FROM public.import_runs WHERE user_id=auth.uid() AND source_hash=p_hash;
  IF FOUND THEN
    IF v_existing.date_offset<>p_offset OR NOT private.is_workspace_member(v_existing.workspace_id) THEN RAISE EXCEPTION 'Import conflict' USING ERRCODE='23505'; END IF;
    RETURN v_existing.workspace_id;
  END IF;
  IF jsonb_typeof(p_accounts) IS DISTINCT FROM 'array' OR jsonb_typeof(p_categories) IS DISTINCT FROM 'array' OR jsonb_typeof(p_movements) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Invalid arrays' USING ERRCODE='22023'; END IF;
  IF jsonb_array_length(p_accounts) NOT BETWEEN 1 AND 100 OR jsonb_array_length(p_categories)>1002 OR jsonb_array_length(p_movements)>10000 THEN RAISE EXCEPTION 'Import limits exceeded' USING ERRCODE='22023'; END IF;
  INSERT INTO public.workspaces(id,name,base_currency) VALUES(p_workspace,trim(p_name),p_accounts->0->>'currency');
  INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES(p_workspace,auth.uid(),'owner');
  INSERT INTO public.import_runs(workspace_id,user_id,source_hash,date_offset) VALUES(p_workspace,auth.uid(),p_hash,p_offset) RETURNING id INTO v_run;
  FOR a IN SELECT value FROM jsonb_array_elements(p_accounts) LOOP
    IF a->>'currency' NOT IN ('HNL','USD','EUR') OR length(trim(a->>'name')) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid account' USING ERRCODE='22023'; END IF;
    v_id=(a->>'id')::uuid; v_open=(a->>'openingMinor')::bigint;
    IF v_open NOT BETWEEN -9007199254740991 AND 9007199254740991 THEN RAISE EXCEPTION 'Invalid opening amount' USING ERRCODE='22023'; END IF;
    INSERT INTO public.accounts(id,workspace_id,name,currency,kind,include_in_total) VALUES(v_id,p_workspace,trim(a->>'name'),a->>'currency','other',(a->>'includeInTotal')::boolean);
    INSERT INTO public.import_references VALUES(v_run,'account',a->>'externalId',v_id);
    IF v_open<>0 THEN
      INSERT INTO public.financial_transactions(id,workspace_id,kind,occurred_at,note,created_by,idempotency_key) VALUES(v_id,p_workspace,'opening_balance','1900-01-01T12:00:00Z','Saldo inicial conciliado del respaldo',auth.uid(),v_id);
      INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor) VALUES(p_workspace,v_id,v_id,a->>'currency',v_open);
    END IF;
  END LOOP;
  FOR c IN SELECT value FROM jsonb_array_elements(p_categories) LOOP
    IF c->>'color' !~ '^#[a-fA-F0-9]{6}$' THEN RAISE EXCEPTION 'Invalid category color' USING ERRCODE='22023'; END IF;
    INSERT INTO public.categories(id,workspace_id,name,kind,color,icon) VALUES((c->>'id')::uuid,p_workspace,trim(c->>'name'),c->>'kind',c->>'color','tag');
    INSERT INTO public.import_references VALUES(v_run,'category',c->>'externalId',(c->>'id')::uuid);
  END LOOP;
  FOR m IN SELECT value FROM jsonb_array_elements(p_movements) LOOP
    v_id=(m->>'id')::uuid; v_amount=(m->>'amountMinor')::bigint;
    IF m->>'kind' NOT IN ('income','expense','transfer') OR v_amount NOT BETWEEN 1 AND 9007199254740991 OR length(m->>'note')>1000 OR (m->>'occurredAt')::timestamptz NOT BETWEEN '1900-01-01'::timestamptz AND '2101-01-01'::timestamptz THEN RAISE EXCEPTION 'Invalid movement' USING ERRCODE='22023'; END IF;
    SELECT currency INTO STRICT v_currency FROM public.accounts WHERE workspace_id=p_workspace AND id=(m->>'accountId')::uuid;
    INSERT INTO public.financial_transactions(id,workspace_id,kind,category_id,occurred_at,note,created_by,idempotency_key)
      VALUES(v_id,p_workspace,m->>'kind',(m->>'categoryId')::uuid,(m->>'occurredAt')::timestamptz,m->>'note',auth.uid(),v_id);
    INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
      VALUES(p_workspace,v_id,(m->>'accountId')::uuid,v_currency,CASE WHEN m->>'kind'='income' THEN v_amount ELSE -v_amount END);
    IF m->>'kind'='transfer' THEN
      SELECT currency INTO STRICT v_target FROM public.accounts WHERE workspace_id=p_workspace AND id=(m->>'destinationId')::uuid;
      IF v_target<>v_currency THEN RAISE EXCEPTION 'Cross-currency transfer' USING ERRCODE='22023'; END IF;
      INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor) VALUES(p_workspace,v_id,(m->>'destinationId')::uuid,v_target,v_amount);
    ELSIF m->>'destinationId' IS NOT NULL THEN RAISE EXCEPTION 'Invalid destination' USING ERRCODE='22023'; END IF;
    INSERT INTO public.import_references VALUES(v_run,'movement',m->>'externalId',v_id);
  END LOOP;
  FOR a IN SELECT value FROM jsonb_array_elements(p_accounts) LOOP
    IF (SELECT balance_minor FROM public.account_balances WHERE workspace_id=p_workspace AND account_id=(a->>'id')::uuid)<>(a->>'expectedMinor')::bigint THEN RAISE EXCEPTION 'Balance reconciliation failed' USING ERRCODE='22023'; END IF;
    UPDATE public.accounts SET archived_at=CASE WHEN (a->>'archived')::boolean THEN now() ELSE NULL END WHERE workspace_id=p_workspace AND id=(a->>'id')::uuid;
  END LOOP;
  FOR c IN SELECT value FROM jsonb_array_elements(p_categories) LOOP
    UPDATE public.categories SET archived_at=CASE WHEN (c->>'archived')::boolean THEN now() ELSE NULL END WHERE workspace_id=p_workspace AND id=(c->>'id')::uuid;
  END LOOP;
  RETURN p_workspace;
END; $$;
REVOKE ALL ON FUNCTION private.import_money_manager(uuid,uuid,text,text,text,jsonb,jsonb,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.import_money_manager(uuid,uuid,text,text,text,jsonb,jsonb,jsonb) TO authenticated;
