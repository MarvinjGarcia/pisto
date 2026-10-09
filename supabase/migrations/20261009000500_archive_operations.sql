-- Archiving changes availability, never historical balances or references.
CREATE FUNCTION private.set_account_archived(p_workspace uuid,p_id uuid,p_archived boolean) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Write access denied' USING ERRCODE='42501';
  END IF;
  IF p_archived IS NULL THEN RAISE EXCEPTION 'Invalid state' USING ERRCODE='22023'; END IF;
  UPDATE public.accounts SET archived_at=CASE WHEN p_archived THEN coalesce(archived_at,now()) ELSE NULL END
    WHERE workspace_id=p_workspace AND id=p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Account not found' USING ERRCODE='P0002'; END IF;
  RETURN p_id;
END; $$;
CREATE FUNCTION private.set_category_archived(p_workspace uuid,p_id uuid,p_archived boolean) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Write access denied' USING ERRCODE='42501';
  END IF;
  IF p_archived IS NULL THEN RAISE EXCEPTION 'Invalid state' USING ERRCODE='22023'; END IF;
  UPDATE public.categories SET archived_at=CASE WHEN p_archived THEN coalesce(archived_at,now()) ELSE NULL END
    WHERE workspace_id=p_workspace AND id=p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Category not found' USING ERRCODE='P0002'; END IF;
  RETURN p_id;
END; $$;
REVOKE ALL ON FUNCTION private.set_account_archived(uuid,uuid,boolean),private.set_category_archived(uuid,uuid,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.set_account_archived(uuid,uuid,boolean),private.set_category_archived(uuid,uuid,boolean) TO authenticated;

-- Lock referenced resources until the movement commits. An archive racing a write
-- waits for it, or the write sees archived_at and fails atomically.
CREATE FUNCTION private.require_active_movement_resource() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_archived timestamptz;
BEGIN
  IF TG_TABLE_NAME='transaction_entries' THEN
    SELECT archived_at INTO v_archived FROM public.accounts WHERE workspace_id=NEW.workspace_id AND id=NEW.account_id FOR SHARE;
  ELSE
    IF NEW.category_id IS NULL THEN RETURN NEW; END IF;
    SELECT archived_at INTO v_archived FROM public.categories WHERE workspace_id=NEW.workspace_id AND id=NEW.category_id FOR SHARE;
  END IF;
  IF NOT FOUND OR v_archived IS NOT NULL THEN RAISE EXCEPTION 'Resource unavailable; restore before use' USING ERRCODE='22023'; END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION private.require_active_movement_resource() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER active_entry_account BEFORE INSERT OR UPDATE OF account_id,workspace_id ON public.transaction_entries
FOR EACH ROW EXECUTE FUNCTION private.require_active_movement_resource();
CREATE TRIGGER active_movement_category BEFORE INSERT OR UPDATE OF category_id ON public.financial_transactions
FOR EACH ROW EXECUTE FUNCTION private.require_active_movement_resource();
