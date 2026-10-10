import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
const mobile = new URL('../apps/mobile/', import.meta.url);
const read = url => existsSync(url) ? parseEnv(readFileSync(url, 'utf8')) : {};
try {
  const local = read(new URL('.env', mobile));
  const web = read(new URL('../web/.env', mobile));
  // Explicit public allowlist: never read or forward apps/api/.env.
  const config = {
    SUPABASE_URL: local.SUPABASE_URL ?? web.VITE_SUPABASE_URL,
    SUPABASE_PUBLISHABLE_KEY: local.SUPABASE_PUBLISHABLE_KEY ?? web.VITE_SUPABASE_PUBLISHABLE_KEY,
    API_BASE_URL: local.API_BASE_URL ?? 'http://10.0.2.2:3000/api/v1',
  };
  if (!config.SUPABASE_URL || !config.SUPABASE_PUBLISHABLE_KEY) throw new Error('Configura la URL y clave pública de Supabase en apps/web/.env o apps/mobile/.env.');
  if (new URL(config.SUPABASE_URL).protocol !== 'https:') throw new Error('Supabase requiere una URL HTTPS.');
  let privileged = config.SUPABASE_PUBLISHABLE_KEY.startsWith('sb_secret_');
  if (config.SUPABASE_PUBLISHABLE_KEY.split('.').length === 3) {
    try { privileged ||= JSON.parse(Buffer.from(config.SUPABASE_PUBLISHABLE_KEY.split('.')[1], 'base64url').toString()).role !== 'anon'; }
    catch { privileged = true; }
  }
  if (privileged) throw new Error('La app solo admite claves públicas, nunca secret o service_role.');
  const api = new URL(config.API_BASE_URL);
  if (!['http:', 'https:'].includes(api.protocol) || api.username || api.password) throw new Error('API_BASE_URL debe ser una URL HTTP/HTTPS sin credenciales.');
  writeFileSync(new URL('dart-defines.local.json', mobile), JSON.stringify(config, null, 2) + '\n', { mode: 0o600 });
  console.log('Configuración pública de Flutter preparada.');
} catch (error) {
  // Configuration parsing errors can contain input values: do not echo them.
  console.error(error?.constructor === Error ? error.message : 'No pudimos preparar la configuración pública. Revisa los archivos .env.');
  process.exitCode = 1;
}
