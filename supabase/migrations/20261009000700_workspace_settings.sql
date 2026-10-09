-- Only workspace administrators may update presentation/default settings.
-- Changing the default currency does not rewrite accounts or ledger entries.
GRANT UPDATE (name, base_currency) ON public.workspaces TO authenticated;
CREATE POLICY workspaces_update_settings ON public.workspaces
  FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.workspace_members m
    WHERE m.workspace_id=workspaces.id AND m.user_id=(SELECT auth.uid())
      AND m.role IN ('owner','admin')))
  WITH CHECK (EXISTS (SELECT 1 FROM public.workspace_members m
    WHERE m.workspace_id=workspaces.id AND m.user_id=(SELECT auth.uid())
      AND m.role IN ('owner','admin')));
