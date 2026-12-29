import { requireSupabase } from './supabase'
import { pendingWrites } from './pendingWrites'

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

/** El servidor dijo que no: es seguro que no guardó nada y se puede corregir. Sin respuesta no se sabe. */
export const wasRejected = (cause: unknown) =>
  cause instanceof ApiError && cause.status >= 400 && cause.status < 500

/**
 * ¿Queda la duda de si llegó a crearse? Tras no recibir respuesta, solo un «esos datos no valen» asegura
 * que no; un permiso caducado o un conflicto al repetirlo no dice nada de la primera vez.
 */
export const maybeCreated = (cause: unknown, before: boolean) =>
  !wasRejected(cause) || (before && ![400, 422].includes((cause as ApiError).status))

export async function apiRequest<T>(
  path: string,
  options: RequestInit = {},
  showValidationMessage = false,
): Promise<T> {
  const write = !['GET', 'HEAD'].includes((options.method ?? 'GET').toUpperCase())
  if (write) pendingWrites.value++
  try {
    return await sendRequest<T>(path, options, showValidationMessage)
  } finally {
    if (write) pendingWrites.value--
  }
}

async function sendRequest<T>(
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
  const read = (options.method ?? 'GET').toUpperCase() === 'GET'
  let response!: Response
  // Two bounded attempts for reads only: at most 90 seconds, no keepalive polling.
  for (let attempt = 0; attempt < (read ? 2 : 1); attempt++) {
    const controller = new AbortController()
    const cancel = () => controller.abort()
    options.signal?.addEventListener('abort', cancel, { once: true })
    if (options.signal?.aborted) controller.abort()
    const timeout = setTimeout(cancel, read ? 45_000 : 20_000)
    try {
      response = await fetch(`${base.replace(/\/$/, '')}${path}`, {
        ...options,
        headers,
        signal: controller.signal,
      })
      if (read && attempt === 0 && [502, 503, 504].includes(response.status)) {
        await response.body?.cancel()
        continue
      }
      break
    } catch (cause) {
      if (options.signal?.aborted) throw cause
      if (read && attempt === 0) continue
      throw new ApiError(
        read
          ? 'No pudimos conectar con el servidor. Revisa tu conexión e inténtalo nuevamente.'
          : 'No pudimos confirmar la operación. Revisa la lista antes de intentar guardar nuevamente.',
        0,
      )
    } finally {
      clearTimeout(timeout)
      options.signal?.removeEventListener('abort', cancel)
    }
  }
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
