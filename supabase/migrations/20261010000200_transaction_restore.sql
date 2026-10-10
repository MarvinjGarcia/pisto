-- Deshacer una anulación: el movimiento vuelve a contar en los saldos exactamente como antes
-- (las partidas nunca se tocaron al anular). Queda constancia en el historial («restore»).
ALTER TABLE public.transaction_revisions DROP CONSTRAINT IF EXISTS transaction_revisions_action_check;
ALTER TABLE public.transaction_revisions ADD CONSTRAINT transaction_revisions_action_check
  CHECK (action IN ('edit','cancel','restore'));

CREATE FUNCTION private.restore_transaction(p_workspace uuid,p_id uuid)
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
  -- Restaurar un movimiento que ya está activo no hace nada (un reintento no duplica el historial).
  IF v_existing.deleted_at IS NOT NULL THEN
    -- Una cuenta archivada no recibe movimientos de vuelta: primero se restaura la cuenta.
    IF EXISTS(SELECT 1 FROM public.transaction_entries e JOIN public.accounts a
        ON a.workspace_id=e.workspace_id AND a.id=e.account_id
        WHERE e.workspace_id=p_workspace AND e.transaction_id=p_id AND a.archived_at IS NOT NULL) THEN
      RAISE EXCEPTION 'Restore the archived account first' USING ERRCODE='22023';
    END IF;
    PERFORM private.record_transaction_revision(p_workspace,p_id,'restore');
    UPDATE public.financial_transactions SET deleted_at=NULL,deleted_by=NULL WHERE workspace_id=p_workspace AND id=p_id;
  END IF;
  RETURN p_id;
END;
$$;
REVOKE ALL ON FUNCTION private.restore_transaction(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.restore_transaction(uuid,uuid) TO authenticated;
