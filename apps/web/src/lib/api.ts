import { requireSupabase } from './supabase'

export interface Identity {
  user: { id: string; email?: string }
  profile: { id: string; display_name: string; timezone: string } | null
  workspaces: { id: string; name: string; base_currency: string; role: string }[]
}

/** Error de la API con el estado HTTP, para distinguir un rechazo definitivo (4xx) de una duda. */
export class ApiError extends Error {
  readonly status: number
  constructor(message: string, status: number) {
    super(message)
    this.name = 'ApiError'
    this.status = status
  }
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
    throw new ApiError(
      typeof body?.message === 'string' && body.message.length <= 400
        ? body.message
        : 'No pudimos procesar el respaldo. Revisa su tamaño y formato.',
      response.status,
    )
  }
  if (response.status === 401)
    throw new ApiError('Tu sesión no es válida. Vuelve a iniciar sesión.', 401)
  if (response.status === 403)
    throw new ApiError('No tienes permiso para modificar este espacio.', 403)
  if (response.status === 404)
    throw new ApiError('No encontramos el registro o el espacio solicitado.', 404)
  if (response.status === 409)
    throw new ApiError(
      'Este intento ya se guardó con otros datos. Recarga la lista antes de crear otro registro.',
      409,
    )
  if (response.status === 400)
    throw new ApiError('Revisa los datos ingresados y el formato de los campos.', 400)
  if (!response.ok)
    throw new ApiError('No pudimos completar la operación. Intenta nuevamente.', response.status)
  return response.json() as Promise<T>
}

export function getIdentity(signal?: AbortSignal): Promise<Identity> {
  return apiRequest('/me', { signal })
}
