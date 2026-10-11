// Captures only the public landing (desktop and mobile, light and dark) after its animations finish.
// Usage: node tools/ux-audit/web/landing.mjs [label]   (default label: landing)
// Needs the web dev server running (UX_WEB_URL, default http://localhost:5173).
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { ORIGIN } from './mock.mjs';

const label = process.argv[2] ?? 'landing';
const out = fileURLToPath(new URL(`../../../output/ux-audit/web/${label}/`, import.meta.url));
mkdirSync(out, { recursive: true });

const profiles = [
  { id: 'desktop-light', viewport: { width: 1440, height: 900 }, theme: 'light', mobile: false },
  { id: 'desktop-dark', viewport: { width: 1440, height: 900 }, theme: 'dark', mobile: false },
  { id: 'tablet-light', viewport: { width: 820, height: 1100 }, theme: 'light', mobile: false },
  { id: 'mobile-light', viewport: { width: 390, height: 844 }, theme: 'light', mobile: true },
  { id: 'mobile-dark', viewport: { width: 390, height: 844 }, theme: 'dark', mobile: true },
];
const hideDevtools = '[id*="vue-devtools"], [class*="vue-devtools"], #__vue-devtools-container__ { display: none !important; }';

const browser = await chromium.launch({ channel: process.env.UX_BROWSER_CHANNEL ?? 'msedge', headless: true });
for (const profile of profiles) {
  const context = await browser.newContext({
    viewport: profile.viewport, deviceScaleFactor: 1, isMobile: profile.mobile, hasTouch: profile.mobile,
    colorScheme: profile.theme, locale: 'es-HN', timezoneId: 'America/Tegucigalpa',
  });
  await context.addInitScript((theme) => localStorage.setItem('money-manager.theme', theme), profile.theme);
  const page = await context.newPage();
  await page.goto(ORIGIN + '/', { waitUntil: 'networkidle' });
  await page.addStyleTag({ content: hideDevtools });
  await page.waitForTimeout(3200); // la maqueta termina su secuencia
  await page.screenshot({ path: `${out}${profile.id}-landing-top.png` });
  await page.screenshot({ path: `${out}${profile.id}-landing.png`, fullPage: true });
  await context.close();
}
await browser.close();
console.log(out);
