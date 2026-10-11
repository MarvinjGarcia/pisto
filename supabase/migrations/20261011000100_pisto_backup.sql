-- Native backups restore into a NEW workspace. No existing records are changed.
CREATE FUNCTION private.import_pisto_backup(p_context uuid,p_workspace uuid,p_name text,p_hash text,p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_existing public.import_runs; v_run uuid; a jsonb; c jsonb; m jsonb; e jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_context AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Write access denied' USING ERRCODE='42501';
  END IF;
  IF p_workspace IS NULL OR p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100 OR p_hash IS NULL OR p_hash !~ '^[a-f0-9]{64}$'
    OR p_data->>'format' IS DISTINCT FROM 'pisto' OR p_data->>'version' IS DISTINCT FROM '1'
    OR jsonb_typeof(p_data->'accounts') IS DISTINCT FROM 'array' OR jsonb_typeof(p_data->'categories') IS DISTINCT FROM 'array' OR jsonb_typeof(p_data->'movements') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Invalid backup' USING ERRCODE='22023';
  END IF;
  IF jsonb_array_length(p_data->'accounts')>100 OR jsonb_array_length(p_data->'categories')>1002 OR jsonb_array_length(p_data->'movements')>10000 THEN
    RAISE EXCEPTION 'Backup too large' USING ERRCODE='22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_hash,0));
  SELECT * INTO v_existing FROM public.import_runs WHERE user_id=auth.uid() AND source_hash=p_hash;
  IF FOUND THEN
    IF v_existing.source<>'pisto' OR NOT private.is_workspace_member(v_existing.workspace_id) THEN RAISE EXCEPTION 'Import conflict' USING ERRCODE='23505'; END IF;
    RETURN v_existing.workspace_id;
  END IF;
  INSERT INTO public.workspaces(id,name,base_currency) VALUES(p_workspace,trim(p_name),p_data->'workspace'->>'baseCurrency');
  INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES(p_workspace,auth.uid(),'owner');
  INSERT INTO public.import_runs(workspace_id,user_id,source,source_hash,date_offset) VALUES(p_workspace,auth.uid(),'pisto',p_hash,'+00:00') RETURNING id INTO v_run;
  FOR a IN SELECT value FROM jsonb_array_elements(p_data->'accounts') LOOP
    INSERT INTO public.accounts(id,workspace_id,name,currency,kind,include_in_total,archived_at,created_at)
      VALUES((a->>'id')::uuid,p_workspace,a->>'name',a->>'currency',a->>'kind',(a->>'includeInTotal')::boolean,NULL,(a->>'createdAt')::timestamptz);
    INSERT INTO public.import_references VALUES(v_run,'account',coalesce(a->>'externalId',a->>'id'),(a->>'id')::uuid);
  END LOOP;
  FOR c IN SELECT value FROM jsonb_array_elements(p_data->'categories') LOOP
    INSERT INTO public.categories(id,workspace_id,name,kind,color,icon,archived_at)
      VALUES((c->>'id')::uuid,p_workspace,c->>'name',c->>'kind',c->>'color',c->>'icon',NULL);
    INSERT INTO public.import_references VALUES(v_run,'category',coalesce(c->>'externalId',c->>'id'),(c->>'id')::uuid);
  END LOOP;
  FOR m IN SELECT value FROM jsonb_array_elements(p_data->'movements') LOOP
    IF length(m->>'note')>1000 OR jsonb_typeof(m->'entries') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Invalid movement' USING ERRCODE='22023'; END IF;
    INSERT INTO public.financial_transactions(id,workspace_id,kind,category_id,occurred_at,note,created_by,idempotency_key,created_at,deleted_at,deleted_by)
      VALUES((m->>'id')::uuid,p_workspace,m->>'kind',(m->>'categoryId')::uuid,(m->>'occurredAt')::timestamptz,m->>'note',auth.uid(),(m->>'id')::uuid,(m->>'createdAt')::timestamptz,(m->>'deletedAt')::timestamptz,CASE WHEN m->>'deletedAt' IS NOT NULL THEN auth.uid() END);
    FOR e IN SELECT value FROM jsonb_array_elements(m->'entries') LOOP
      INSERT INTO public.transaction_entries(workspace_id,transaction_id,account_id,currency,amount_minor)
        VALUES(p_workspace,(m->>'id')::uuid,(e->>'accountId')::uuid,e->>'currency',(e->>'amountMinor')::bigint);
    END LOOP;
    INSERT INTO public.import_references VALUES(v_run,'movement',coalesce(m->>'externalId',m->>'id'),(m->>'id')::uuid);
  END LOOP;
  -- Validate even cancelled movements and enforce reconciliation before return.
  FOR m IN SELECT value FROM jsonb_array_elements(p_data->'movements') LOOP
    PERFORM private.assert_movement((m->>'id')::uuid);
  END LOOP;
  FOR a IN SELECT value FROM jsonb_array_elements(p_data->'accounts') LOOP
    IF (SELECT balance_minor FROM public.account_balances WHERE workspace_id=p_workspace AND account_id=(a->>'id')::uuid) IS DISTINCT FROM (a->>'expectedMinor')::numeric THEN
      RAISE EXCEPTION 'Balance reconciliation failed' USING ERRCODE='22023';
    END IF;
    UPDATE public.accounts SET archived_at=(a->>'archivedAt')::timestamptz WHERE workspace_id=p_workspace AND id=(a->>'id')::uuid;
  END LOOP;
  -- Restore archive state only after historical entries are inserted. Normal
  -- active-resource triggers stay enabled for all ordinary writes.
  FOR c IN SELECT value FROM jsonb_array_elements(p_data->'categories') LOOP
    UPDATE public.categories SET archived_at=(c->>'archivedAt')::timestamptz WHERE workspace_id=p_workspace AND id=(c->>'id')::uuid;
  END LOOP;
  RETURN p_workspace;
END; $$;
REVOKE ALL ON FUNCTION private.import_pisto_backup(uuid,uuid,text,text,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.import_pisto_backup(uuid,uuid,text,text,jsonb) TO authenticated;
