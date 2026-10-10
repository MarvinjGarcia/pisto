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
const open = async (query) => {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, locale: 'es-HN', timezoneId: 'America/Tegucigalpa' });
  const page = await context.newPage();
  page.on('pageerror', (e) => log.errors.push(String(e).slice(0, 160)));
  page.on('request', (r) => { const u = r.url(); if (!u.startsWith(base) && !u.startsWith('blob:') && !u.startsWith('data:')) log.external.add(u.slice(0, 90)); });
  await page.goto(base + query, { waitUntil: 'networkidle' });
  await page.waitForTimeout(3500); // Flutter boot
  return { context, page };
};
const shot = async (page, name) => { await page.waitForTimeout(700); await page.screenshot({ path: join(out, `m-${name}.png`) }); };
const tap = async (page, name) => {
  const button = page.getByRole('button', { name }).first();
  if (await button.count()) { await button.click({ force: true }); await page.waitForTimeout(900); return; }
  const node = page.locator('flt-semantics[aria-label]').filter({ hasText: name }).first();
  if (await node.count()) { await node.click({ force: true }); await page.waitForTimeout(900); return; }
  log.missing.push(String(name));
};
const scroll = async (page, dy) => { await page.mouse.move(195, 520); await page.mouse.wheel(0, dy); await page.waitForTimeout(700); };
const drawer = async (page, item) => { await tap(page, /navigation menu/i); await tap(page, item); };

{ // signed out
  const { context, page } = await open('');
  await shot(page, 'login');
  await tap(page, /Crear cuenta/);
  await shot(page, 'register');
  await context.close();
}
{ // signed in, light
  const { context, page } = await open('?in=1');
  await shot(page, 'summary');
  await tap(page, /navigation menu/i);
  await shot(page, 'drawer');
  await tap(page, /^Cuentas/);
  await shot(page, 'accounts');
  await drawer(page, /^Categorías/);
  await shot(page, 'categories');
  await drawer(page, /^Movimientos/);
  await shot(page, 'movements');
  await scroll(page, 700);
  await shot(page, 'movements-scrolled');
  await scroll(page, -2000);
  await tap(page, /Filtros/);
  await shot(page, 'movements-filters');
  await tap(page, /Filtros/);
  await tap(page, /Nuevo movimiento/);
  await shot(page, 'movement-form');
  await context.close();
}
{
  const { context, page } = await open('?in=1');
  await drawer(page, /^Estadísticas/);
  await shot(page, 'statistics');
  await scroll(page, 700);
  await shot(page, 'statistics-scrolled');
  await scroll(page, 900);
  await shot(page, 'statistics-scrolled2');
  await scroll(page, -4000);
  await tap(page, /Desde/);
  await shot(page, 'datepicker');
  await context.close();
}
{
  const { context, page } = await open('?in=1');
  await drawer(page, /^Configuración/);
  await shot(page, 'settings');
  await context.close();
}
{ // dark
  const { context, page } = await open('?in=1&theme=dark');
  await shot(page, 'dark-summary');
  await drawer(page, /^Movimientos/);
  await shot(page, 'dark-movements');
  await drawer(page, /^Estadísticas/);
  await shot(page, 'dark-statistics');
  await context.close();
}

// Contact sheets: four phones side by side, easier to review than 18 separate images.
const sheets = [
  ['login', 'register', 'summary', 'drawer'],
  ['accounts', 'categories', 'movements', 'movements-scrolled'],
  ['movement-form', 'movements-filters', 'statistics', 'statistics-scrolled'],
  ['datepicker', 'settings', 'dark-summary', 'dark-movements'],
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
