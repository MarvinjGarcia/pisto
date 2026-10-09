import { requireSupabase } from './supabase'

export interface Identity {
  user: { id: string; email?: string }
  profile: { id: string; display_name: string; timezone: string } | null
  workspaces: { id: string; name: string; base_currency: string; role: string }[]
}

export async function apiRequest<T>(path: string, options: RequestInit = {}): Promise<T> {
  const { data, error } = await requireSupabase().auth.getSession()
  if (error || !data.session) throw new Error('Inicia sesión para continuar.')
  const base = import.meta.env.VITE_API_BASE_URL || 'http://localhost:3000/api/v1'
  const response = await fetch(`${base.replace(/\/$/, '')}${path}`, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...options.headers,
      Authorization: `Bearer ${data.session.access_token}`,
    },
  })
  if (response.status === 401) throw new Error('Tu sesión no es válida. Vuelve a iniciar sesión.')
  if (response.status === 403) throw new Error('No tienes permiso para modificar este espacio.')
  if (response.status === 404)
    throw new Error('No encontramos el registro o el espacio solicitado.')
  if (response.status === 409)
    throw new Error(
      'Este intento ya se guardó con otros datos. Recarga la lista antes de crear otro registro.',
    )
  if (response.status === 400)
    throw new Error('Revisa los datos ingresados y el formato de los campos.')
  if (!response.ok) throw new Error('No pudimos completar la operación. Intenta nuevamente.')
  return response.json() as Promise<T>
}

export function getIdentity(signal?: AbortSignal): Promise<Identity> {
  return apiRequest('/me', { signal })
}
