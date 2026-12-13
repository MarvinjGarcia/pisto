-- Avisos de los bancos por correo que quedan «por confirmar».
--
-- Un script en la cuenta de Google de la persona lee solo los avisos de los
-- bancos y los manda a la API con una llave de avisos. La API guarda el hash de
-- la llave, nunca la llave. Cada aviso queda pendiente hasta que la persona lo
-- confirma (se vuelve un movimiento con el mismo id) o lo descarta. La cuenta
-- de cada tarjeta se aprende al confirmar.
-- Aplicar ANTES de desplegar la API que lo usa.

CREATE TABLE public.notice_keys (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  key_hash text NOT NULL UNIQUE CHECK (key_hash ~ '^[0-9a-f]{64}$'),
  hint text NOT NULL CHECK (char_length(hint) BETWEEN 1 AND 8),
  created_at timestamptz NOT NULL DEFAULT now(),
  last_used_at timestamptz,
  revoked_at timestamptz
);
CREATE INDEX notice_keys_workspace_idx ON public.notice_keys(workspace_id,created_at);

CREATE TABLE public.pending_movements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  source text NOT NULL DEFAULT 'email' CHECK (source IN ('email')),
  provider text NOT NULL CHECK (provider IN ('bac','promerica','ficohsa','atlantida','kash')),
  fingerprint text NOT NULL CHECK (fingerprint ~ '^[0-9a-f]{64}$'),
  kind text NOT NULL CHECK (kind IN ('income','expense','transfer')),
  amount_minor bigint NOT NULL CHECK (amount_minor BETWEEN 1 AND 9007199254740991),
  currency text NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  occurred_at timestamptz NOT NULL,
  description text NOT NULL CHECK (char_length(description) <= 200),
  instrument text CHECK (instrument ~ '^\d{4}$'),
  counterpart text CHECK (char_length(counterpart) <= 60),
  reference text CHECK (char_length(reference) <= 60),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','discarded')),
  transaction_id uuid,
  received_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  resolved_by uuid REFERENCES auth.users(id),
  UNIQUE (workspace_id,fingerprint),
  CHECK ((status='confirmed') = (transaction_id IS NOT NULL))
);
CREATE INDEX pending_movements_open_idx ON public.pending_movements(workspace_id,status,occurred_at);

-- La cuenta de Pisto que corresponde a una tarjeta o cuenta del banco.
CREATE TABLE public.notice_instruments (
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id),
  provider text NOT NULL,
  instrument text NOT NULL CHECK (instrument ~ '^\d{4}$'),
  account_id uuid NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id,provider,instrument),
  FOREIGN KEY (workspace_id,account_id) REFERENCES public.accounts(workspace_id,id)
);

ALTER TABLE public.notice_keys ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pending_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notice_instruments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notice_keys, public.pending_movements, public.notice_instruments FROM anon, authenticated;
GRANT SELECT ON public.pending_movements, public.notice_instruments TO authenticated;
GRANT SELECT (id,workspace_id,user_id,hint,created_at,last_used_at,revoked_at) ON public.notice_keys TO authenticated;
CREATE POLICY notice_keys_read ON public.notice_keys FOR SELECT TO authenticated
  USING (user_id=(SELECT auth.uid()) AND private.is_workspace_member(workspace_id));
CREATE POLICY pending_movements_read ON public.pending_movements FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));
CREATE POLICY notice_instruments_read ON public.notice_instruments FOR SELECT TO authenticated
  USING (private.is_workspace_member(workspace_id));

CREATE FUNCTION private.require_writer(p_workspace uuid) RETURNS void
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace
    AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
END;
$$;

-- Crea una llave de avisos para quien llama. Se guarda solo el hash.
CREATE FUNCTION private.create_notice_key(p_workspace uuid,p_hash text,p_hint text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid;
BEGIN
  PERFORM private.require_writer(p_workspace);
  IF (SELECT count(*) FROM public.notice_keys WHERE workspace_id=p_workspace
    AND user_id=auth.uid() AND revoked_at IS NULL) >= 5 THEN
    RAISE EXCEPTION 'Too many notice keys' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.notice_keys(workspace_id,user_id,key_hash,hint)
    VALUES(p_workspace,auth.uid(),p_hash,p_hint) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

CREATE FUNCTION private.revoke_notice_key(p_workspace uuid,p_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  UPDATE public.notice_keys SET revoked_at=coalesce(revoked_at,now())
    WHERE workspace_id=p_workspace AND id=p_id AND user_id=auth.uid();
  IF NOT FOUND THEN RAISE EXCEPTION 'Notice key not found' USING ERRCODE='P0002'; END IF;
END;
$$;

-- Lo llama la API con la llave del script, sin sesión de usuario: la llave
-- decide el espacio. Devuelve 'added' o 'duplicate'; null si la llave no sirve.
CREATE FUNCTION private.add_pending_movement(
  p_key_hash text,p_provider text,p_fingerprint text,p_kind text,p_amount bigint,p_currency text,
  p_occurred timestamptz,p_description text,p_instrument text,p_counterpart text,p_reference text
) RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_key public.notice_keys;
BEGIN
  SELECT k.* INTO v_key FROM public.notice_keys k
    JOIN public.workspace_members m ON m.workspace_id=k.workspace_id AND m.user_id=k.user_id
      AND m.role IN ('owner','admin','member')
    WHERE k.key_hash=p_key_hash AND k.revoked_at IS NULL;
  IF NOT FOUND THEN RETURN NULL; END IF;
  UPDATE public.notice_keys SET last_used_at=now() WHERE id=v_key.id;
  INSERT INTO public.pending_movements(workspace_id,provider,fingerprint,kind,amount_minor,currency,
    occurred_at,description,instrument,counterpart,reference)
  VALUES(v_key.workspace_id,p_provider,p_fingerprint,p_kind,p_amount,p_currency,
    p_occurred,left(p_description,200),p_instrument,left(p_counterpart,60),left(p_reference,60))
  ON CONFLICT (workspace_id,fingerprint) DO NOTHING;
  RETURN CASE WHEN FOUND THEN 'added' ELSE 'duplicate' END;
END;
$$;

-- Un correo que no es movimiento solo confirma que la llave sigue activa.
CREATE FUNCTION private.check_notice_key(p_key_hash text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  UPDATE public.notice_keys k SET last_used_at=now()
    WHERE k.key_hash=p_key_hash AND k.revoked_at IS NULL
      AND EXISTS(SELECT 1 FROM public.workspace_members m WHERE m.workspace_id=k.workspace_id
        AND m.user_id=k.user_id AND m.role IN ('owner','admin','member'));
  RETURN FOUND;
END;
$$;

-- Marca un aviso como confirmado (el movimiento ya se guardó con su mismo id)
-- o descartado, y aprende la cuenta de la tarjeta.
CREATE FUNCTION private.resolve_pending_movement(p_workspace uuid,p_id uuid,p_status text,p_account uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_pending public.pending_movements;
BEGIN
  PERFORM private.require_writer(p_workspace);
  IF p_status NOT IN ('confirmed','discarded','pending') THEN
    RAISE EXCEPTION 'Invalid status' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_pending FROM public.pending_movements WHERE workspace_id=p_workspace AND id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Pending movement not found' USING ERRCODE='P0002'; END IF;
  IF p_status='confirmed' THEN
    IF NOT EXISTS(SELECT 1 FROM public.financial_transactions WHERE workspace_id=p_workspace AND id=p_id) THEN
      RAISE EXCEPTION 'Movement not saved' USING ERRCODE='22023';
    END IF;
    IF v_pending.status='discarded' THEN
      RAISE EXCEPTION 'Pending movement was discarded' USING ERRCODE='23505';
    END IF;
    UPDATE public.pending_movements SET status='confirmed',transaction_id=p_id,
      resolved_at=coalesce(resolved_at,now()),resolved_by=coalesce(resolved_by,auth.uid())
      WHERE workspace_id=p_workspace AND id=p_id;
    IF v_pending.instrument IS NOT NULL AND p_account IS NOT NULL THEN
      INSERT INTO public.notice_instruments(workspace_id,provider,instrument,account_id)
        VALUES(p_workspace,v_pending.provider,v_pending.instrument,p_account)
      ON CONFLICT (workspace_id,provider,instrument) DO UPDATE SET account_id=excluded.account_id,updated_at=now();
    END IF;
  ELSE
    IF v_pending.status='confirmed' THEN
      RAISE EXCEPTION 'Pending movement was confirmed' USING ERRCODE='23505';
    END IF;
    UPDATE public.pending_movements SET status=p_status,
      resolved_at=CASE WHEN p_status='pending' THEN NULL ELSE now() END,
      resolved_by=CASE WHEN p_status='pending' THEN NULL ELSE auth.uid() END
      WHERE workspace_id=p_workspace AND id=p_id;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION private.require_writer(uuid) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION private.create_notice_key(uuid,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION private.revoke_notice_key(uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION private.add_pending_movement(text,text,text,text,bigint,text,timestamptz,text,text,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION private.resolve_pending_movement(uuid,uuid,text,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION private.check_notice_key(text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.check_notice_key(text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.create_notice_key(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.revoke_notice_key(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION private.add_pending_movement(text,text,text,text,bigint,text,timestamptz,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.resolve_pending_movement(uuid,uuid,text,uuid) TO authenticated;
