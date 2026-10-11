-- Per-user creation receipts make retries safe without exposing private metadata.
CREATE TABLE private.workspace_creations (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  operation_id uuid NOT NULL,
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  payload jsonb NOT NULL,
  PRIMARY KEY(user_id,operation_id)
);
REVOKE ALL ON private.workspace_creations FROM PUBLIC,anon,authenticated;
CREATE FUNCTION private.create_workspace(p_operation uuid,p_name text,p_currency text,p_defaults boolean)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid; v_payload jsonb; v_existing private.workspace_creations;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_operation IS NULL OR p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100 OR p_currency NOT IN ('HNL','USD','EUR') OR p_currency IS NULL OR p_defaults IS NULL THEN
    RAISE EXCEPTION 'Invalid workspace' USING ERRCODE='22023';
  END IF;
  v_payload=jsonb_build_object('name',trim(p_name),'currency',p_currency,'defaults',p_defaults);
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||p_operation::text,0));
  SELECT * INTO v_existing FROM private.workspace_creations WHERE user_id=auth.uid() AND operation_id=p_operation;
  IF FOUND THEN
    IF v_existing.payload<>v_payload OR NOT private.is_workspace_member(v_existing.workspace_id) THEN RAISE EXCEPTION 'Creation conflict' USING ERRCODE='23505'; END IF;
    RETURN v_existing.workspace_id;
  END IF;
  INSERT INTO public.workspaces(name,base_currency) VALUES(trim(p_name),p_currency) RETURNING id INTO v_id;
  INSERT INTO public.workspace_members(workspace_id,user_id,role) VALUES(v_id,auth.uid(),'owner');
  IF p_defaults THEN
    INSERT INTO public.categories(workspace_id,name,kind,color,icon)
    SELECT v_id,name,kind,color,icon FROM (VALUES
      ('Alimentación','expense','#c77733','utensils'),('Transporte','expense','#477aa3','car'),
      ('Vivienda','expense','#8a6d48','house'),('Servicios','expense','#648983','house'),
      ('Salud','expense','#b96068','heart'),('Compras','expense','#a36b8f','shopping-cart'),
      ('Educación','expense','#7871aa','briefcase-business'),('Entretenimiento','expense','#b58a3d','gift'),
      ('Suscripciones','expense','#6583a1','tag'),('Otros gastos','expense','#827a6c','wallet'),
      ('Salario','income','#438568','briefcase-business'),('Negocios','income','#4d847f','banknote'),
      ('Regalos','income','#789450','gift'),('Otros ingresos','income','#65866e','wallet')
    ) AS defaults(name,kind,color,icon);
  END IF;
  INSERT INTO private.workspace_creations VALUES(auth.uid(),p_operation,v_id,v_payload);
  RETURN v_id;
END; $$;
REVOKE ALL ON FUNCTION private.create_workspace(uuid,text,text,boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.create_workspace(uuid,text,text,boolean) TO authenticated;
