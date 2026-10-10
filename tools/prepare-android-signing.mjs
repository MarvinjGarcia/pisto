// One-time local signing setup. Never overwrites an existing key or password.
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { resolve } from 'node:path';
const keytool = process.argv[2];
const directory = process.argv[3];
if (!keytool || !directory) throw new Error('Usage: node tools/prepare-android-signing.mjs <keytool> <private-directory>');
const properties = new URL('../apps/mobile/android/key.properties', import.meta.url);
const store = resolve(directory, 'pisto-release.jks');
const backup = resolve(directory, 'key.properties');
if (existsSync(properties) || existsSync(store) || existsSync(backup)) throw new Error('Signing files already exist; reuse them, do not overwrite.');
mkdirSync(directory, { recursive: true });
const password = randomBytes(32).toString('hex');
const result = spawnSync(keytool, ['-genkeypair','-v','-keystore',store,'-storetype','JKS','-alias','pisto-release','-keyalg','RSA','-keysize','2048','-validity','10000','-dname','CN=Pisto, OU=Personal, O=Pisto, C=HN','-storepass:env','PISTO_SIGN_PASSWORD','-keypass:env','PISTO_SIGN_PASSWORD'], {
  env: { ...process.env, PISTO_SIGN_PASSWORD: password }, encoding: 'utf8',
});
if (result.status !== 0) throw new Error('Keytool failed. No credentials printed.');
const contents = `storePassword=${password}\nkeyPassword=${password}\nkeyAlias=pisto-release\nstoreFile=${store.replaceAll('\\','/')}\n`;
writeFileSync(backup, contents, { mode: 0o600, flag: 'wx' });
writeFileSync(properties, contents, { mode: 0o600, flag: 'wx' });
console.log('Signing key created outside the repository; local Gradle configuration ready. Back up both private files securely.');
