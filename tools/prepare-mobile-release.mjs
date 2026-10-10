// Generate public release configuration; never copy API credentials into the APK.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
const mobile = new URL('../apps/mobile/', import.meta.url);
const read = url => existsSync(url) ? parseEnv(readFileSync(url, 'utf8')) : {};
const local = read(new URL('.env', mobile));
const web = read(new URL('../web/.env', mobile));
const key = local.SUPABASE_PUBLISHABLE_KEY ?? web.VITE_SUPABASE_PUBLISHABLE_KEY;
const url = local.SUPABASE_URL ?? web.VITE_SUPABASE_URL;
if (!key || !url || url !== 'https://loasrjnvhsalzwcinucl.supabase.co') throw new Error('Missing public configuration for the personal Pisto project.');
let publicKey = key.startsWith('sb_publishable_');
if (key.split('.').length === 3) {
  try { publicKey = JSON.parse(Buffer.from(key.split('.')[1], 'base64url')).role === 'anon'; } catch { publicKey = false; }
}
if (!publicKey) throw new Error('Release only accepts a public Supabase key.');
writeFileSync(new URL('dart-defines.release.json', mobile), JSON.stringify({
  SUPABASE_URL: url,
  SUPABASE_PUBLISHABLE_KEY: key,
  API_BASE_URL: 'https://pisto-api.onrender.com/api/v1',
  AUTH_REDIRECT_URL: 'pisto://auth-callback',
}, null, 2) + '\n', { mode: 0o600 });
console.log('Public release configuration ready; local debug settings unchanged.');
