// Builds the real Flutter app for the browser with in-memory fake repositories.
// It works on a temporary COPY under output/ux-audit/mobile/.build, so apps/mobile
// is never modified and no local configuration (dart-defines.local.json) is copied.
// Usage: node tools/ux-audit/mobile/build.mjs
import { cpSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const path = (relative) => fileURLToPath(new URL(relative, import.meta.url));
const source = path('../../../apps/mobile/');
const work = path('../../../output/ux-audit/mobile/.build/');

rmSync(work, { recursive: true, force: true });
mkdirSync(work, { recursive: true });
// `assets/` lleva la tipografía (Gabarito), que pubspec.yaml declara.
for (const entry of ['lib', 'assets', 'pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml'])
  cpSync(`${source}${entry}`, `${work}${entry}`, { recursive: true });
writeFileSync(`${work}dart-defines.local.json`, '{}'); // declared as an asset in pubspec.yaml
cpSync(path('../../../apps/mobile/tool/ux_audit/audit_main.dart'), `${work}lib/audit_main.dart`);

// `flutter` is a .bat on Windows, so it needs a shell; the arguments are constants.
const flutter = (...args) => {
  const command = ['flutter', ...args].join(' ');
  const result = spawnSync(command, { cwd: work, stdio: 'inherit', shell: true });
  if (result.status !== 0) throw new Error(`${command} failed`);
};
flutter('create', '.', '--platforms=web', '--project-name', 'money_manager');
flutter('pub', 'get');
flutter('build', 'web', '--release', '-t', 'lib/audit_main.dart', '--no-web-resources-cdn');
console.log(`Built: ${work}build/web`);
