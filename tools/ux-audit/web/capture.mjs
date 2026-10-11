// Captures the web app (landing, login, 7 modules, key forms) with mocked data.
// Usage: node tools/ux-audit/web/capture.mjs [label]   (default label: current)
// Needs the web dev server running (npm run dev:web) and `apps/web/.env` present.
import { mkdirSync, readdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { ORIGIN, install } from './mock.mjs';

const label = process.argv[2] ?? 'current';
const out = fileURLToPath(new URL(`../../../output/ux-audit/web/${label}/`, import.meta.url));
mkdirSync(out, { recursive: true });

const profiles = [
  { id: 'desktop-light', viewport: { width: 1440, height: 900 }, theme: 'light', mobile: false },
  { id: 'desktop-dark', viewport: { width: 1440, height: 900 }, theme: 'dark', mobile: false },
  { id: 'mobile-light', viewport: { width: 390, height: 844 }, theme: 'light', mobile: true },
  { id: 'mobile-dark', viewport: { width: 390, height: 844 }, theme: 'dark', mobile: true },
];
const publicRoutes = [['landing', '/'], ['login', '/login'], ['recover', '/login?modo=recuperar'], ['link-expired', '/restablecer']];
const privateRoutes = [
  ['dashboard', '/dashboard'], ['accounts', '/dashboard/accounts'], ['categories', '/dashboard/categories'],
  ['transactions', '/dashboard/transactions'], ['imports', '/dashboard/imports'],
  ['statistics', '/dashboard/statistics'], ['settings', '/dashboard/settings'],
];
// Full set on desktop-light; key screens elsewhere.
const only = {
  'desktop-dark': new Set(['landing', 'login', 'recover', 'dashboard', 'transactions', 'statistics']),
  'mobile-light': new Set(['landing', 'login', 'recover', 'link-expired', 'dashboard', 'accounts', 'transactions', 'statistics', 'settings']),
  'mobile-dark': new Set(['landing', 'dashboard', 'statistics']),
};
const hideDevtools = '[id*="vue-devtools"], [class*="vue-devtools"], #__vue-devtools-container__ { display: none !important; }';

async function metrics(page) {
  return page.evaluate(() => {
    const small = [];
    for (const e of document.querySelectorAll('a,button,input:not([type=hidden]),select,textarea')) {
      const r = e.getBoundingClientRect();
      if (r.width > 0 && r.height > 0 && (r.width < 44 || r.height < 44))
        small.push(`${e.tagName.toLowerCase()}:${(e.innerText || e.getAttribute('aria-label') || e.name || e.type || '').trim().slice(0, 24)} ${Math.round(r.width)}x${Math.round(r.height)}`);
    }
    const h1 = document.querySelector('h1')?.getBoundingClientRect();
    return {
      overflowX: document.documentElement.scrollWidth > innerWidth + 1,
      docHeight: document.documentElement.scrollHeight,
      h1Top: h1 ? Math.round(h1.top) : null,
      smallTargets: small.length,
      animations: document.getAnimations().length,
    };
  });
}

const browser = await chromium.launch({ channel: process.env.UX_BROWSER_CHANNEL ?? 'msedge', headless: true });
const report = {};
const log = { blocked: [], unmocked: [], consoleErrors: [] };

for (const profile of profiles) {
  const context = await browser.newContext({
    viewport: profile.viewport, deviceScaleFactor: 1, isMobile: profile.mobile, hasTouch: profile.mobile,
    colorScheme: profile.theme, locale: 'es-HN', timezoneId: 'America/Tegucigalpa',
  });
  await context.addInitScript((theme) => localStorage.setItem('money-manager.theme', theme), profile.theme);
  await context.addInitScript((css) => {
    document.addEventListener('DOMContentLoaded', () => {
      const style = document.createElement('style');
      style.textContent = css;
      document.head.appendChild(style);
    });
  }, hideDevtools);
  await install(context, log);
  const page = await context.newPage();
  page.on('console', (m) => m.type() === 'error' && log.consoleErrors.push(`${profile.id}: ${m.text().slice(0, 160)}`));
  const want = (name) => !only[profile.id] || only[profile.id].has(name);
  const settle = async () => { await page.addStyleTag({ content: hideDevtools }); await page.waitForTimeout(500); };
  const shoot = async (name, route) => {
    if (!want(name)) return;
    await page.goto(ORIGIN + route, { waitUntil: 'networkidle' });
    await settle();
    if (name === 'landing') await page.waitForTimeout(3000); // la maqueta termina su secuencia
    await page.screenshot({ path: `${out}${profile.id}-${name}.png`, fullPage: true });
    report[`${profile.id}-${name}`] = await metrics(page);
  };
  for (const [name, route] of publicRoutes) await shoot(name, route);
  if (profile.theme === 'light') {
    await page.goto(ORIGIN + '/login', { waitUntil: 'networkidle' });
    await page.getByRole('button', { name: 'Crear una cuenta' }).click();
    await settle();
    await page.screenshot({ path: `${out}${profile.id}-login-register.png` });
  }
  // Sign in through the real form against the mocked auth endpoint.
  await page.goto(ORIGIN + '/login', { waitUntil: 'networkidle' });
  await page.fill('#email', 'demo@example.invalid');
  await page.fill('#password', 'demo-password-1');
  await page.click('form.auth-form button[type=submit]');
  await page.waitForURL('**/dashboard', { timeout: 15000 });
  for (const [name, route] of privateRoutes) await shoot(name, route);

  // Forms (desktop and mobile, light only).
  if (profile.theme === 'light') {
    await page.goto(ORIGIN + '/dashboard/transactions', { waitUntil: 'networkidle' });
    await page.getByRole('button', { name: /Nuevo movimiento/ }).first().click();
    await settle();
    await page.screenshot({ path: `${out}${profile.id}-transactions-form.png` });
    await page.goto(ORIGIN + '/dashboard/accounts', { waitUntil: 'networkidle' });
    await page.getByRole('button', { name: /Nueva cuenta/ }).click();
    await settle();
    await page.screenshot({ path: `${out}${profile.id}-accounts-form.png` });
    await page.goto(ORIGIN + '/dashboard/categories', { waitUntil: 'networkidle' });
    await page.getByRole('button', { name: /Nueva categoría/ }).click();
    await settle();
    await page.screenshot({ path: `${out}${profile.id}-categories-form.png`, fullPage: true });
    await page.goto(ORIGIN + '/dashboard/settings', { waitUntil: 'networkidle' });
    await page.getByRole('combobox', { name: 'Zona horaria' }).click();
    await settle();
    await page.screenshot({ path: `${out}${profile.id}-settings-picker.png` });
  }
  await context.close();
}
await browser.close();
writeFileSync(`${out}report.json`, JSON.stringify({ report, ...log }, null, 2));
console.log(JSON.stringify({
  label,
  out,
  shots: readdirSync(out).filter((f) => f.endsWith('.png')).length,
  blocked: [...new Set(log.blocked)],
  unmocked: [...new Set(log.unmocked)],
  consoleErrors: log.consoleErrors.slice(0, 8),
}, null, 2));
