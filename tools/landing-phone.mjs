// Las pantallas del teléfono de la landing: corre la app móvil de verdad con datos inventados
// (`apps/mobile/tool/landing`), la fotografía mientras anota un café y guarda las imágenes en WebP en
// `apps/web/public/phone`. Se ejecuta a mano cuando cambian la Billetera o Registrar.
//
// Uso: node tools/landing-phone.mjs   (necesita Flutter y un Chrome instalado)
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';

const path = (relative) => fileURLToPath(new URL(relative, import.meta.url));
const out = path('../apps/web/public/phone/');
const width = 700; // En la página mide unos 290 px: nítida también en pantallas de mucha densidad.
const captures = mkdtempSync(join(tmpdir(), 'pisto-landing-'));

try {
  const run = spawnSync(
    'flutter',
    ['test', 'tool/landing/landing_captures_test.dart', `--dart-define=PISTO_CAPTURES=${captures}`],
    { cwd: path('../apps/mobile/'), stdio: 'inherit', shell: process.platform === 'win32' },
  );
  if (run.status !== 0) throw new Error('No se pudieron tomar las capturas.');

  const browser = await chromium.launch({ channel: process.env.UX_BROWSER_CHANNEL ?? 'chrome' });
  const page = await browser.newPage();
  mkdirSync(out, { recursive: true });
  for (const file of readdirSync(captures).sort()) {
    const png = readFileSync(join(captures, file)).toString('base64');
    const webp = await page.evaluate(
      async ([data, w]) => {
        const image = new Image();
        image.src = `data:image/png;base64,${data}`;
        await image.decode();
        const canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = Math.round((w * image.height) / image.width);
        const context = canvas.getContext('2d');
        context.imageSmoothingQuality = 'high';
        context.drawImage(image, 0, 0, canvas.width, canvas.height);
        return canvas.toDataURL('image/webp', 0.92).split(',')[1];
      },
      [png, width],
    );
    const bytes = Buffer.from(webp, 'base64');
    writeFileSync(join(out, file.replace('.png', '.webp')), bytes);
    console.log(`${file.replace('.png', '.webp')}  ${(bytes.length / 1024).toFixed(1)} KB`);
  }
  await browser.close();
} finally {
  rmSync(captures, { recursive: true, force: true });
}
