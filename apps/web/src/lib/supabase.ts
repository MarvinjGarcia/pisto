import { AuthClient } from '@supabase/auth-js'

const url = import.meta.env.VITE_SUPABASE_URL
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY

/**
 * Solo el inicio de sesión de Supabase: los datos van por la API de Pisto. Es el mismo cliente que arma
 * `createClient`, con las mismas opciones y la misma clave donde se guarda la sesión, pero sin la base
 * de datos, los archivos ni el tiempo real, que la web no usa y pesaban más que él.
 */
function authClient(url: string, key: string) {
  const base = new URL(url)
  return new AuthClient({
    url: new URL('auth/v1', url.endsWith('/') ? url : `${url}/`).href,
    headers: { Authorization: `Bearer ${key}`, apikey: key },
    storageKey: `sb-${base.hostname.split('.')[0]}-auth-token`,
    autoRefreshToken: true,
    persistSession: true,
    detectSessionInUrl: true,
    flowType: 'implicit',
  })
}

export const supabase = url && key ? { auth: authClient(url, key) } : null

export function requireSupabase() {
  if (!supabase) throw new Error('Falta configurar la conexión de la aplicación.')
  return supabase
}
