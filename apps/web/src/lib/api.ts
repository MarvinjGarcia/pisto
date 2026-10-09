import { requireSupabase } from './supabase'

export interface Identity {
  user: { id: string; email?: string }
  profile: { id: string; display_name: string; timezone: string } | null
  workspaces: { id: string; name: string; base_currency: string; role: string }[]
}

export async function apiRequest<T>(
  path: string,
  options: RequestInit = {},
  showValidationMessage = false,
): Promise<T> {
  const { data, error } = await requireSupabase().auth.getSession()
  if (error || !data.session) throw new Error('Inicia sesión para continuar.')
  const base = import.meta.env.VITE_API_BASE_URL || 'http://localhost:3000/api/v1'
  const headers = new Headers(options.headers)
  if (options.body !== undefined && !headers.has('Content-Type'))
    headers.set('Content-Type', 'application/json')
  headers.set('Authorization', `Bearer ${data.session.access_token}`)
  const response = await fetch(`${base.replace(/\/$/, '')}${path}`, {
    ...options,
    headers,
  })
  if (showValidationMessage && [400, 409, 413, 503].includes(response.status)) {
    const body = (await response.json().catch(() => null)) as { message?: unknown } | null
    throw new Error(
      typeof body?.message === 'string' && body.message.length <= 400
        ? body.message
        : 'No pudimos procesar el respaldo. Revisa su tamaño y formato.',
    )
  }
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
