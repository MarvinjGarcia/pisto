-- More card backgrounds. Presentation only: balances, movements and existing
-- designs do not change. Apply BEFORE deploying the API that sends them.
ALTER TABLE public.accounts DROP CONSTRAINT accounts_card_design_check;
ALTER TABLE public.accounts ADD CONSTRAINT accounts_card_design_check
  CHECK (card_design IN ('plain','gradient','rings','waves','diagonal','dots','grid','topo','stripes','mesh','monogram'));

CREATE OR REPLACE FUNCTION private.set_account_card_design(p_workspace uuid,p_id uuid,p_design text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members
    WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_design IS NULL OR p_design NOT IN ('plain','gradient','rings','waves','diagonal','dots','grid','topo','stripes','mesh','monogram') THEN
    RAISE EXCEPTION 'Invalid card design' USING ERRCODE='22023';
  END IF;
  UPDATE public.accounts SET card_design=p_design
    WHERE workspace_id=p_workspace AND id=p_id AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'Account not found' USING ERRCODE='P0002'; END IF;
END;
$$;
