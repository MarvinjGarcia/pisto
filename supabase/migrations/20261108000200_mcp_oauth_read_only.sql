-- OAuth client tokens must not update the two tables that expose direct writes
-- to the authenticated role. Other financial tables grant SELECT only; write
-- functions live in the private schema and are not exposed via the Data API.
CREATE POLICY profiles_oauth_read_only ON public.profiles
  AS RESTRICTIVE FOR UPDATE TO authenticated
  USING ((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'client_id') IS NULL)
  WITH CHECK ((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'client_id') IS NULL);

CREATE POLICY workspaces_oauth_read_only ON public.workspaces
  AS RESTRICTIVE FOR UPDATE TO authenticated
  USING ((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'client_id') IS NULL)
  WITH CHECK ((nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'client_id') IS NULL);
