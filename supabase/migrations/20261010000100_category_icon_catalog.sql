-- The list of icons a category may use now lives in one place, the API DTO
-- (apps/api/src/categories/icon-catalog.ts), so extending it no longer needs a
-- migration. The database keeps a structural guarantee: the value must be a plain
-- identifier (lowercase words joined by single hyphens, up to 40 characters), which
-- rules out URLs, paths, markup and anything else a client could try to store.
-- Clients that do not know an identifier fall back to the generic icon.
CREATE OR REPLACE FUNCTION private.create_category(
  p_workspace uuid, p_id uuid, p_name text, p_kind text, p_color text, p_icon text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_existing public.categories;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace
    AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_id IS NULL OR p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100
    OR p_kind IS NULL OR p_kind NOT IN ('income','expense')
    OR p_color IS NULL OR p_color !~ '^#[0-9a-fA-F]{6}$'
    OR p_icon IS NULL OR length(p_icon) > 40 OR p_icon !~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$' THEN
    RAISE EXCEPTION 'Invalid category data' USING ERRCODE='22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text,0));
  SELECT * INTO v_existing FROM public.categories WHERE id=p_id;
  IF FOUND THEN
    IF v_existing.workspace_id=p_workspace AND v_existing.name=trim(p_name)
      AND v_existing.kind=p_kind AND v_existing.color=lower(p_color)
      AND v_existing.icon=p_icon AND v_existing.archived_at IS NULL THEN RETURN p_id; END IF;
    RAISE EXCEPTION 'Category operation conflict' USING ERRCODE='23505';
  END IF;
  INSERT INTO public.categories(id,workspace_id,name,kind,color,icon)
    VALUES(p_id,p_workspace,trim(p_name),p_kind,lower(p_color),p_icon);
  RETURN p_id;
END;
$$;

CREATE OR REPLACE FUNCTION private.update_category(
  p_workspace uuid, p_id uuid, p_name text, p_color text, p_icon text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.workspace_members WHERE workspace_id=p_workspace
    AND user_id=auth.uid() AND role IN ('owner','admin','member')) THEN
    RAISE EXCEPTION 'Workspace write access denied' USING ERRCODE='42501';
  END IF;
  IF p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 1 AND 100
    OR p_color IS NULL OR p_color !~ '^#[0-9a-fA-F]{6}$'
    OR p_icon IS NULL OR length(p_icon) > 40 OR p_icon !~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$' THEN
    RAISE EXCEPTION 'Invalid category data' USING ERRCODE='22023';
  END IF;
  -- The kind is immutable: changing it would invalidate historical movements.
  UPDATE public.categories SET name=trim(p_name),color=lower(p_color),icon=p_icon
    WHERE workspace_id=p_workspace AND id=p_id AND archived_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'Category not found' USING ERRCODE='P0002'; END IF;
  RETURN p_id;
END;
$$;

-- CREATE OR REPLACE keeps the existing privileges; stating them again keeps this
-- migration correct if it is ever applied to a database where they were lost.
REVOKE ALL ON FUNCTION private.create_category(uuid,uuid,text,text,text,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.update_category(uuid,uuid,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.create_category(uuid,uuid,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.update_category(uuid,uuid,text,text,text) TO authenticated;
