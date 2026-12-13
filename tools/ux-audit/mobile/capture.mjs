// Captures the Flutter app (built by build.mjs) at 390x844 @2x and writes contact sheets.
// Usage: node tools/ux-audit/mobile/capture.mjs [label]   (default label: current)
import http from 'node:http';
import { createReadStream, existsSync, mkdirSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { extname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { chromium } from 'playwright-core';

const label = process.argv[2] ?? 'current';
const root = fileURLToPath(new URL('../../../output/ux-audit/mobile/', import.meta.url));
const site = join(root, '.build', 'build', 'web');
const out = join(root, label);
if (!existsSync(site)) throw new Error('Run `node tools/ux-audit/mobile/build.mjs` first.');
mkdirSync(out, { recursive: true });

const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.otf': 'font/otf', '.ttf': 'font/ttf', '.css': 'text/css', '.ico': 'image/x-icon' };
const server = http.createServer((req, res) => {
  let pathname = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (pathname.endsWith('/')) pathname += 'index.html';
  const file = join(site, pathname);
  if (!file.startsWith(site) || !existsSync(file) || statSync(file).isDirectory()) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream' });
  createReadStream(file).pipe(res);
});
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${server.address().port}/`;

const browser = await chromium.launch({
  channel: process.env.UX_BROWSER_CHANNEL ?? 'msedge',
  headless: true,
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
});
const log = { errors: [], external: new Set(), missing: [] };
const open = async (query, boot = 3500) => {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, locale: 'es-HN', timezoneId: 'America/Tegucigalpa' });
  const page = await context.newPage();
  page.on('pageerror', (e) => log.errors.push(String(e).slice(0, 160)));
  page.on('request', (r) => { const u = r.url(); if (!u.startsWith(base) && !u.startsWith('blob:') && !u.startsWith('data:')) log.external.add(u.slice(0, 90)); });
  await page.goto(base + query, { waitUntil: 'networkidle' });
  await page.waitForTimeout(boot); // Flutter boot
  return { context, page };
};
const shot = async (page, name) => { await page.waitForTimeout(700); await page.screenshot({ path: join(out, `m-${name}.png`) }); };
const tap = async (page, name) => {
  // Flutter web exposes chips (ChoiceChip/ActionChip) as checkboxes, everything else tappable as buttons.
  for (const role of ['button', 'checkbox']) {
    const target = page.getByRole(role, { name }).first();
    if (await target.count()) { await target.click({ force: true }); await page.waitForTimeout(900); return; }
  }
  const node = page.locator('flt-semantics[aria-label]').filter({ hasText: name }).first();
  if (await node.count()) { await node.click({ force: true }); await page.waitForTimeout(900); return; }
  log.missing.push(String(name));
};
const scroll = async (page, dy) => { await page.mouse.move(195, 520); await page.mouse.wheel(0, dy); await page.waitForTimeout(700); };

{ // signed out
  const { context, page } = await open('');
  await shot(page, 'login');
  await tap(page, /Crear cuenta/);
  await shot(page, 'register');
  await context.close();
}
{ // signed in, light: tabs, Más, profile, modules
  const { context, page } = await open('?in=1');
  await shot(page, 'summary');
  await scroll(page, 560);
  await shot(page, 'summary-scrolled');
  await scroll(page, 620);
  await shot(page, 'summary-scrolled2');
  await scroll(page, -3000);
  await tap(page, /Ocultar saldos/);
  await shot(page, 'summary-hidden');
  await tap(page, /Mostrar saldos/);
  await tap(page, /Mi cuenta/);
  await shot(page, 'profile');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  await tap(page, /^Más/);
  await shot(page, 'more');
  await tap(page, /^Cuentas/);
  await shot(page, 'accounts');
  await tap(page, /Atrás/);
  await tap(page, /^Categorías/);
  await shot(page, 'categories');
  await tap(page, /Atrás/);
  await tap(page, /^Movimientos/);
  await shot(page, 'movements');
  await scroll(page, 700);
  await shot(page, 'movements-scrolled');
  await scroll(page, 700);
  await shot(page, 'movements-strip'); // la tarjeta ya se fue: franja fija arriba
  await scroll(page, -2000);
  await tap(page, /Farmacia/);
  await shot(page, 'movement-detail');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  await tap(page, /^Filtros/);
  await shot(page, 'movements-filters');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  await tap(page, /Registrar movimiento/);
  await page.waitForTimeout(500);
  await shot(page, 'fan'); // el «+» abre los tres atajos
  await tap(page, /^Gasto$/);
  await page.waitForTimeout(800);
  await shot(page, 'quickadd-empty');
  // El importe es un campo de texto con el teclado del dispositivo: se teclea (ya tiene el foco).
  await page.keyboard.type('450');
  await page.waitForTimeout(300);
  await tap(page, /Alimentación/);
  await shot(page, 'quickadd-filled');
  // Al guardar: la palomita que se dibuja y qué se guardó.
  await tap(page, /^Guardar gasto$/);
  await page.waitForTimeout(450);
  await shot(page, 'quickadd-saved');
  await context.close();
}
{
  const { context, page } = await open('?in=1');
  await tap(page, /^Estadísticas/);
  await shot(page, 'statistics');
  await scroll(page, 520);
  await shot(page, 'statistics-scrolled');
  await scroll(page, 760);
  await shot(page, 'statistics-scrolled2');
  await scroll(page, -4000);
  await tap(page, /Ver como tabla/);
  await scroll(page, 560);
  await shot(page, 'statistics-table');
  await scroll(page, -4000);
  await tap(page, /Este año/);
  await shot(page, 'statistics-year');
  await tap(page, /Otro/);
  await page.waitForTimeout(600);
  await shot(page, 'datepicker');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  await tap(page, /90 días/);
  await scroll(page, -4000);
  await tap(page, /Ocultar tabla/);
  await scroll(page, 1000);
  await tap(page, /Alimentación[\s\S]*movimiento/);
  await shot(page, 'stats-to-movements');
  await context.close();
}
{
  const { context, page } = await open('?in=1');
  await tap(page, /^Más/);
  await tap(page, /^Configuración/);
  await shot(page, 'settings');
  await context.close();
}
{ // avatar: la hoja para elegirlo y cómo queda en el encabezado
  const { context, page } = await open('?in=1');
  await tap(page, /^Mi cuenta/);
  await page.waitForTimeout(600);
  await tap(page, /Cambiar avatar/);
  await page.waitForTimeout(600);
  await tap(page, /^Jaguar$/);
  await tap(page, /^Color 7$/);
  await shot(page, 'avatar-picker');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(500);
  await page.keyboard.press('Escape');
  await shot(page, 'avatar-header');
  await context.close();
}
{ // mascotas: elegirla en Apariencia, y Barrito y Guara en vacíos y errores
  const { context, page } = await open('?in=1');
  await tap(page, /^Más/);
  await tap(page, /^Apariencia/);
  await page.waitForTimeout(600);
  // La sección Mascota queda al final: una ventana alta la deja a la vista.
  await page.setViewportSize({ width: 390, height: 1900 });
  await page.waitForTimeout(800);
  await scroll(page, 3000);
  await tap(page, /^Mascota Guara/);
  await page.waitForTimeout(1600);
  await shot(page, 'mascot-picker');
  await context.close();
}
for (const mascot of ['barrito', 'guara']) {
  const { context, page } = await open(`?in=1&data=empty&mascot=${mascot}`);
  await tap(page, /^Movimientos/);
  await page.waitForTimeout(1600);
  await shot(page, `mascot-empty-${mascot}`);
  await context.close();
}
{ // la temporada del calendario se anuncia una vez, con la mascota
  const { context, page } = await open('?in=1', 1200);
  for (const ms of [0, 500, 1000]) {
    await page.waitForTimeout(ms ? 500 : 0);
    await page.screenshot({ path: join(out, `m-season-hello-${ms}.png`) });
  }
  await context.close();
}
for (const season of ['patrio', 'verano', 'navidad']) { // el adorno de temporada en la tarjeta
  const { context, page } = await open(`?in=1&season=${season}`);
  await page.waitForTimeout(5000); // que pase el saludo de la temporada
  await shot(page, `season-${season}`);
  await context.close();
}
{ // esqueletos de carga: ?wait deja las cuentas sin llegar
  const { context, page } = await open('?in=1&wait=600000');
  await shot(page, 'skeleton-home');
  await tap(page, /^Movimientos/);
  await shot(page, 'skeleton-movements');
  await tap(page, /^Estadísticas/);
  await shot(page, 'skeleton-statistics');
  await context.close();
}
{ // dark
  const { context, page } = await open('?in=1&theme=dark');
  await shot(page, 'dark-summary');
  await tap(page, /^Movimientos/);
  await shot(page, 'dark-movements');
  await tap(page, /Registrar movimiento/);
  await page.waitForTimeout(500);
  await shot(page, 'dark-fan'); // los atajos sobre el fondo oscuro
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  await tap(page, /^Billetera/);
  await scroll(page, 560);
  await shot(page, 'dark-summary-scrolled');
  await scroll(page, -3000);
  await tap(page, /^Estadísticas/);
  await shot(page, 'dark-statistics');
  await scroll(page, 760);
  await shot(page, 'dark-statistics-scrolled');
  await context.close();
}

{ // 10.6: accounts and categories, forms and pickers (tidy data)
  const { context, page } = await open('?in=1');
  await tap(page, /^Más/);
  await tap(page, /^Cuentas/);
  await tap(page, /Nueva cuenta/);
  await page.waitForTimeout(500);
  await shot(page, 'account-form');
  await tap(page, /Cancelar/);
  await tap(page, /Atrás/);
  await tap(page, /^Categorías/);
  await tap(page, /Nueva categoría/);
  await page.waitForTimeout(500);
  await page.getByRole('textbox').first().click({ force: true });
  await page.keyboard.type('Gasolina');
  await page.waitForTimeout(500);
  await shot(page, 'category-form');
  await tap(page, /^Icono/);
  await page.waitForTimeout(700);
  await shot(page, 'icon-picker');
  await context.close();
}
{ // 10.6: what an import leaves behind, and the assistants that tidy it
  const { context, page } = await open('?in=1&data=legacy');
  await tap(page, /^Más/);
  await tap(page, /^Categorías/);
  await shot(page, 'categories-legacy');
  await tap(page, /sin icono propio/);
  await page.waitForTimeout(800);
  await shot(page, 'organizer');
  await scroll(page, 700);
  await shot(page, 'organizer-scrolled');
  await scroll(page, -3000);
  await tap(page, /^Aplicar/);
  await page.waitForTimeout(1500);
  await shot(page, 'categories-organized');
  await tap(page, /Atrás/);
  await tap(page, /^Cuentas/);
  await shot(page, 'accounts-legacy');
  await tap(page, /cuentas sin tipo/);
  await page.waitForTimeout(800);
  await shot(page, 'classifier');
  await tap(page, /^Aplicar/);
  await page.waitForTimeout(1500);
  await shot(page, 'accounts-classified');
  await tap(page, /Atrás/);
  await scroll(page, 600); // «Más» ya no cabe entero: Configuración queda abajo
  await tap(page, /^Configuración/);
  await page.waitForTimeout(800);
  await tap(page, /^Zona horaria/);
  await page.waitForTimeout(700);
  await shot(page, 'tz-picker');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(600);
  // La moneda del espacio ya no se edita en Configuración, sino en Espacios.
  await context.close();
}
{ // 10.6: a brand-new space, before anything is created
  const { context, page } = await open('?in=1&data=empty');
  await shot(page, 'home-empty');
  await tap(page, /^Movimientos/);
  await shot(page, 'movements-empty');
  await tap(page, /^Estadísticas/);
  await shot(page, 'statistics-empty');
  await tap(page, /^Más/);
  await tap(page, /^Cuentas/);
  await shot(page, 'accounts-empty');
  await tap(page, /Atrás/);
  await tap(page, /^Categorías/);
  await shot(page, 'categories-empty');
  await context.close();
}
{ // 10.6: sign-in help and the page the email link opens
  const { context, page } = await open('');
  await tap(page, /Olvidaste/);
  await shot(page, 'login-reset');
  await context.close();
}
{
  const { context, page } = await open('?in=1&screen=recovery');
  await page.waitForTimeout(2200);
  await shot(page, 'new-password');
  await context.close();
}

{ // 10.4b: About, in its own page so nothing left open gets in the way
  const { context, page } = await open('?in=1');
  await tap(page, /^Más/);
  await tap(page, /^Acerca de/);
  await page.waitForTimeout(800);
  await shot(page, 'about');
  await context.close();
}
// (La búsqueda y el deslizar para anular se prueban con pruebas de widget: el teclado y los
// gestos no se automatizan de forma fiable sobre Flutter web.)
{
  const { context, page } = await open('?in=1');
  await tap(page, /^Movimientos/);
  await tap(page, /Farmacia/);
  await tap(page, /^Corregir/);
  await page.waitForTimeout(900);
  await shot(page, 'movement-edit');
  await context.close();
}

{ // Inicio: deslizar la tarjeta de delante trae la siguiente
  const { context, page } = await open('?in=1');
  await page.mouse.move(300, 470);
  await page.mouse.down();
  await page.mouse.move(180, 472, { steps: 6 });
  await page.waitForTimeout(80);
  await page.screenshot({ path: join(out, 'm-home-dragging.png') });
  await page.mouse.move(40, 474, { steps: 4 });
  await page.mouse.up();
  await shot(page, 'home-swiped');
  await context.close();
}

{ // Inicio: tocar la tarjeta de delante abre el detalle de la cuenta
  const { context, page } = await open('?in=1');
  await tap(page, /^Banco Atlántida, /);
  await page.waitForTimeout(700);
  await shot(page, 'account-detail');
  await scroll(page, 600);
  await shot(page, 'account-detail-scrolled');
  await context.close();
}

// Contact sheets: four phones side by side, easier to review than 18 separate images.
const sheets = [
  ['login', 'register', 'profile', 'more'],
  ['summary', 'summary-scrolled', 'summary-scrolled2', 'summary-hidden'],
  ['accounts', 'movements', 'movement-detail', 'quickadd-filled'],
  ['statistics', 'statistics-scrolled', 'statistics-scrolled2', 'statistics-table'],
  ['statistics-year', 'datepicker', 'stats-to-movements', 'settings'],
  ['dark-summary', 'dark-summary-scrolled', 'dark-statistics', 'dark-statistics-scrolled'],
  ['account-form', 'category-form', 'icon-picker', 'categories'],
  ['categories-legacy', 'organizer', 'organizer-scrolled', 'categories-organized'],
  ['accounts-legacy', 'classifier', 'accounts-classified', 'tz-picker'],
  ['home-empty', 'movements-empty', 'statistics-empty'],
  ['accounts-empty', 'categories-empty', 'login-reset', 'new-password'],
  ['movement-edit', 'about', 'more', 'account-detail'],
  ['account-detail', 'account-detail-scrolled', 'quickadd-empty', 'statistics'],
  ['movements', 'movements-scrolled', 'movements-strip', 'settings'],
];
const sheetPage = await browser.newPage({ viewport: { width: 1600, height: 880 } });
for (const [index, names] of sheets.entries()) {
  const figures = names
    .map((name) => `<figure><img src="${pathToFileURL(join(out, `m-${name}.png`)).href}"><figcaption>${name}</figcaption></figure>`)
    .join('');
  const html = `<body style="margin:0;background:#888;display:flex;gap:10px;padding:10px;font:14px sans-serif"><style>figure{margin:0}img{width:390px;display:block;border:1px solid #333}figcaption{color:#fff;padding:4px}</style>${figures}</body>`;
  const file = join(out, `sheet${index + 1}.html`);
  writeFileSync(file, html);
  await sheetPage.goto(pathToFileURL(file).href);
  await sheetPage.waitForTimeout(500);
  await sheetPage.screenshot({ path: join(out, `sheet${index + 1}.png`) });
}
await browser.close();
server.close();
console.log(JSON.stringify({
  label,
  out,
  shots: readdirSync(out).filter((f) => f.endsWith('.png')).length,
  errors: log.errors,
  external: [...log.external],
  missing: log.missing,
}, null, 2));
