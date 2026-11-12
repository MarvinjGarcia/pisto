-- Account presentation is shared by devices and retained by old API clients.
ALTER TABLE public.accounts ADD COLUMN card_design text NOT NULL DEFAULT 'plain'
  CHECK (card_design IN ('plain','gradient','rings'));

CREATE FUNCTION private.set_account_card_design(p_workspace uuid,p_id uuid,p_design text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members
    WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_design IS NULL OR p_design NOT IN ('plain','gradient','rings') THEN
    RAISE EXCEPTION 'Invalid card design' USING ERRCODE='22023';
  END IF;
  UPDATE public.accounts SET card_design=p_design
    WHERE workspace_id=p_workspace AND id=p_id AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'Account not found' USING ERRCODE='P0002'; END IF;
END;
$$;

CREATE FUNCTION private.create_account_with_design(
  p_workspace uuid,p_id uuid,p_name text,p_kind text,p_currency text,p_opening bigint,
  p_include boolean,p_color text,p_icon text,p_design text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_existing public.accounts;
BEGIN
  -- Match the creation lock before inspecting a possible retry.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text,0));
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members
    WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_existing FROM public.accounts WHERE id=p_id;
  IF FOUND AND v_existing.card_design IS DISTINCT FROM p_design THEN
    RAISE EXCEPTION 'Account operation conflict' USING ERRCODE='23505';
  END IF;
  PERFORM private.create_account(p_workspace,p_id,p_name,p_kind,p_currency,p_opening,p_include,p_color,p_icon);
  PERFORM private.set_account_card_design(p_workspace,p_id,p_design);
  RETURN p_id;
END;
$$;

REVOKE ALL ON FUNCTION private.set_account_card_design(uuid,uuid,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION private.create_account_with_design(uuid,uuid,text,text,text,bigint,boolean,text,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.set_account_card_design(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.create_account_with_design(uuid,uuid,text,text,text,bigint,boolean,text,text,text) TO authenticated;

