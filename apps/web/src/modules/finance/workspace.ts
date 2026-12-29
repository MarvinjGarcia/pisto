import { inject, type ComputedRef, type InjectionKey } from 'vue'
import type { Identity } from '../../lib/api'
export type Workspace = Identity['workspaces'][number]
export const workspaceKey: InjectionKey<ComputedRef<Workspace | null>> = Symbol('workspace')
export function useWorkspace() {
  const workspace = inject(workspaceKey)
  if (!workspace) throw new Error('Los módulos financieros requieren WorkspaceLayout.')
  return workspace
}

/** Quién está usando la app: para saludar, para el menú de cuenta y para su perfil. */
export interface Profile {
  name: string
  email: string
  timezone: string
}
export const profileKey: InjectionKey<ComputedRef<Profile>> = Symbol('profile')
/** Cerrar la sesión, que pregunta antes. La cierra quien arma la pantalla. */
export const signOutKey: InjectionKey<() => Promise<void>> = Symbol('signOut')
export function useProfile() {
  const profile = inject(profileKey)
  if (!profile) throw new Error('Los módulos financieros requieren WorkspaceLayout.')
  return profile
}
