// Lleva los comercios de design/merchants (qué palabras los nombran, su logo o su icono) a la app
// móvil y a la web, en un solo paso para que no se separen:
//   - deja cada logo en comandos simples y en las medidas de su cuadro (0 a 100), ya centrado y
//     del tamaño que le toca: las dos apps solo lo estiran al suyo;
//   - ajusta su color a los fondos claros y a los oscuros hasta que se distinga de su tinte;
//   - en la web cada trazo va en su propio SVG, que solo se descarga si sale en pantalla.
//   node tools/merchants/build.mjs           escribe los archivos
//   node tools/merchants/build.mjs --check   falla si no están al día
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { contrast } from '../design-tokens/contrast.mjs';
import { absolutePath, pathBounds } from './svg-path.mjs';

const SOURCE = 'design/merchants';
const root = new URL('../../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');
const { logos, icons, common } = JSON.parse(read(`${SOURCE}/merchants.json`));
const { themes } = JSON.parse(read('design/tokens.json'));

// ---------------------------------------------------------------- comprobaciones
const catalog = [...read('apps/api/src/categories/icon-catalog.ts').matchAll(/^\s+'([a-z0-9-]+)',$/gm)].map((m) => m[1]);
const ids = new Set();
for (const { id, name, words, icon, ...logo } of [...logos, ...icons, ...common]) {
  if (!/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/.test(id) || ids.has(id)) throw new Error(`Identificador repetido o no válido: ${id}`);
  ids.add(id);
  if (!name || !words?.length) throw new Error(`${id}: faltan el nombre o las palabras.`);
  for (const word of words) if (!/^[a-z0-9]+( [a-z0-9]+)*\$?$/.test(word)) throw new Error(`${id}: «${word}» lleva tildes, mayúsculas o signos.`);
  for (const key of ['color', 'tint', 'light', 'dark']) {
    if (logo[key] !== undefined && !/^#[0-9A-F]{6}$/.test(logo[key])) throw new Error(`${id}: color no válido (${logo[key]}).`);
  }
  if (icon !== undefined && !catalog.includes(icon)) throw new Error(`${id}: «${icon}» no está en el catálogo de iconos.`);
}

// ---------------------------------------------------------------- trazo
/** Lado que ocupa un logo cuadrado dentro del cuadro de 100, y hasta dónde llega uno alargado. */
const SIDE = 54;
const WIDEST = 72;
const TALLEST = 60;
const two = (v) => String(Math.round(v * 100) / 100).replace(/^(-?)0\./, '$1.');

function mark({ id, side = SIDE }) {
  const svg = read(`${SOURCE}/${id}.svg`);
  const paths = [...svg.matchAll(/<path\b[^>]*\sd="([^"]+)"/g)];
  if (paths.length !== 1) throw new Error(`${id}.svg: se esperaba un solo trazo.`);
  if (/\b(transform|fill-rule|clip-rule)=/.test(svg)) throw new Error(`${id}.svg: lleva atributos que no se tienen en cuenta.`);
  const commands = absolutePath(paths[0][1]);
  const { left, top, width, height } = pathBounds(commands);
  // Misma superficie para todos: así uno alargado no se ve más pequeño que uno cuadrado.
  const scale = Math.min(side / Math.sqrt(width * height), WIDEST / width, Math.max(side, TALLEST) / height);
  const [dx, dy] = [50 - (left + width / 2) * scale, 50 - (top + height / 2) * scale];
  return commands.map(([type, ...n]) => type + n.map((v, i) => two(v * scale + (i % 2 ? dy : dx))).join(' ')).join('');
}

// ---------------------------------------------------------------- color
const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
const mix = (over, under, amount) =>
  `#${rgb(over).map((v, i) => Math.round(v * amount + rgb(under)[i] * (1 - amount)).toString(16).padStart(2, '0')).join('')}`.toUpperCase();
const TINT = 0.18; // el mismo de las categorías (TintedDot.tint)
const READABLE = 3;
const grounds = (mode) =>
  Object.entries(themes)
    .filter(([id]) => !id.startsWith('$'))
    .flatMap(([, theme]) => [theme[mode].bg, theme[mode].surface]);

/** Si un color se lee sobre su propio cuadro en todos los fondos de ese modo. */
const readable = (glyph, tint, mode) => grounds(mode).every((ground) => contrast(glyph, mix(tint, ground, TINT)) >= READABLE);

/** El color de la marca, oscurecido (o aclarado) lo justo para leerse, salvo que se haya elegido uno. */
function legible(logo, mode) {
  const { id, color, tint = color, [mode]: chosen } = logo;
  // En claro el cuadro lleva el color de la marca; en oscuro, el ya aclarado: un negro no se vería.
  const box = (glyph) => (mode === 'light' ? tint : glyph);
  if (chosen) {
    if (!readable(chosen, box(chosen), mode)) throw new Error(`${id}: ${chosen} no se lee en ${mode}.`);
    return chosen;
  }
  for (let step = 0; step <= 100; step++) {
    const glyph = mix(mode === 'light' ? '#000000' : '#FFFFFF', color, step / 100);
    if (readable(glyph, box(glyph), mode)) return glyph;
  }
  throw new Error(`${id}: ${color} no se lee en ${mode}.`);
}

// ---------------------------------------------------------------- archivos
const plain = (items) => items.map(({ id, words, icon }) => `  { id: '${id}', words: ${list(words)}, icon: '${icon}' },`).join('\n');
const plainDart = (items) => items.map(({ id, words, icon }) => `  Merchant('${id}', ${list(words, true)}, icon: '${icon}'),`).join('\n');
const list = (words, dart) => `[${words.map((w) => `'${dart ? w.replace('$', '\\$') : w}'`).join(', ')}]`;
const drawn = logos.map((logo) => ({ tint: logo.color, ...logo, light: legible(logo, 'light'), dark: legible(logo, 'dark'), d: mark(logo) }));

const dartColor = (hex) => `Color(0xFF${hex.slice(1)})`;
const dart = `// GENERADO por tools/merchants/build.mjs desde ${SOURCE}. No editar a mano.
import 'dart:ui' show Color;

import 'merchant.dart';

const merchants = <Merchant>[
${drawn
  .map(
    ({ id, words, tint, light, dark, d }) => `  Merchant(
    '${id}',
    ${list(words, true)},
    logo: MerchantLogo(
      tint: ${dartColor(tint)},
      light: ${dartColor(light)},
      dark: ${dartColor(dark)},
      path: '${d}',
    ),
  ),`,
  )
  .join('\n')}
${plainDart(icons)}
];

const commonThings = <Merchant>[
${plainDart(common)}
];
`;

const ts = `// GENERADO por tools/merchants/build.mjs desde ${SOURCE}. No editar a mano.
import type { Merchant } from '../lib/merchants'

export const merchants: Merchant[] = [
${drawn
  .map(
    ({ id, words, tint, light, dark }) => `  {
    id: '${id}',
    words: ${list(words)},
    logo: { tint: '${tint}', light: '${light}', dark: '${dark}' },
  },`,
  )
  .join('\n')}
${plain(icons)}
]

export const commonThings: Merchant[] = [
${plain(common)}
]
`;

const svg = (d) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><path id="logo" d="${d}"/></svg>\n`;

const check = process.argv.includes('--check');
let stale = 0;
for (const [path, content] of [
  ['apps/mobile/lib/features/merchants/merchants.g.dart', dart],
  ['apps/web/src/assets/merchants.generated.ts', ts],
  ...drawn.map(({ id, d }) => [`apps/web/public/merchants/${id}.svg`, svg(d)]),
]) {
  const url = new URL(path, root);
  if (existsSync(url) && readFileSync(url, 'utf8').replace(/\r\n/g, '\n') === content) continue;
  if (check) {
    console.error(`Desactualizado: ${path}. Ejecuta \`npm run merchants\`.`);
    stale++;
  } else {
    mkdirSync(new URL('./', url), { recursive: true });
    writeFileSync(url, content);
    console.log(`Escrito ${path}`);
  }
}
if (stale) process.exit(1);
if (check) console.log('Comercios al día.');
