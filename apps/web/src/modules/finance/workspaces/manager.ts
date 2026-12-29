import { inject, type InjectionKey, type Ref } from 'vue'
import type { Workspace } from '../workspace'
export interface WorkspaceManager {
  spaces: Readonly<Ref<Workspace[]>>
  active: Readonly<Ref<string>>
  select(id: string): Promise<void>
  refresh(preferred?: string): Promise<void>
  busy: Ref<boolean>
}
export const workspaceManagerKey: InjectionKey<WorkspaceManager> = Symbol('workspaceManager')
export function useWorkspaceManager() {
  const manager = inject(workspaceManagerKey)
  if (!manager) throw new Error('WorkspaceLayout required')
  return manager
}

/** Quién puede cambiar el nombre y la moneda de un espacio, que son de todos. */
export const canEditSpace = (space: Workspace) => ['owner', 'admin'].includes(space.role)

const roles: Record<string, string> = {
  owner: 'Propietario',
  admin: 'Administrador',
  member: 'Miembro',
  viewer: 'Solo lectura',
}
export const roleLabel = (role: string) => roles[role] ?? role
