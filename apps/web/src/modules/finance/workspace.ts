import { inject, type ComputedRef, type InjectionKey } from 'vue'
import type { Identity } from '../../lib/api'
export type Workspace = Identity['workspaces'][number]
export const workspaceKey: InjectionKey<ComputedRef<Workspace | null>> = Symbol('workspace')
export function useWorkspace() {
  const workspace = inject(workspaceKey)
  if (!workspace) throw new Error('Los módulos financieros requieren WorkspaceLayout.')
  return workspace
}
