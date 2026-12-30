// Presupuesto de peso de la web (fase 10.8). Se ejecuta después de `npm run build` y falla si la
// carga inicial o el total superan el límite. Mide los archivos de `apps/web/dist` comprimidos con
// gzip, que es lo que viaja por la red.
//
// Uso: node tools/check-web-bundle.mjs
//   Presupuestos (KB gzip): inicial ≤ 170 (lo que baja la primera pantalla: HTML, JS precargado y
//   CSS) y total ≤ 305 (todas las pantallas). Medido el 2026-10-10: inicial ≈ 136, total ≈ 225; el
//   2026-12-30: 144 y 301.5 (eran 300 de tope y ya iba en 299.8 antes de los logos de comercios).
import { readFileSync, readdirSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { fileURLToPath } from 'node:url';

const dist = fileURLToPath(new URL('../apps/web/dist/', import.meta.url));
const budget = { initial: 170, total: 305 };

const kb = (bytes) => bytes / 1024;
const gz = (file) => gzipSync(readFileSync(dist + file), { level: 9 }).length;

let html;
try {
  html = readFileSync(`${dist}index.html`, 'utf8');
} catch {
  console.error('No hay apps/web/dist: ejecuta `npm run build` antes.');
  process.exit(2);
}
const initialFiles = [...new Set([...html.matchAll(/(?:src|href)="\/?(assets\/[^"]+\.(?:js|css))"/g)].map((m) => m[1]))];
const allFiles = readdirSync(`${dist}assets`)
  .filter((name) => /\.(js|css)$/.test(name))
  .map((name) => `assets/${name}`);

const initial = initialFiles.reduce((sum, file) => sum + gz(file), gzipSync(html).length);
const total = allFiles.reduce((sum, file) => sum + gz(file), 0);

console.log(`Carga inicial: ${kb(initial).toFixed(1)} KB gzip (límite ${budget.initial}) · ${initialFiles.length} archivos`);
console.log(`Total JS + CSS: ${kb(total).toFixed(1)} KB gzip (límite ${budget.total}) · ${allFiles.length} archivos`);

const over = [];
if (kb(initial) > budget.initial) over.push('la carga inicial');
if (kb(total) > budget.total) over.push('el total');
if (over.length) {
  console.error(`Se superó el presupuesto de peso: ${over.join(' y ')}. Revisa qué se importó (¿una librería nueva o un icono de más?).`);
  process.exit(1);
}
