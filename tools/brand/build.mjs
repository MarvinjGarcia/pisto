// Lleva el kit de marca vigente (design/brand/<versión>) a la app móvil y a la web:
//   - extrae los trazos del logotipo y del isotipo y genera constantes con el trazo y su
//     recuadro exacto (Dart y TypeScript);
//   - copia, byte a byte, los iconos de Android (capas adaptativas, iconos heredados) y los
//     favicons de la web que el kit ya trae listos;
//   - deriva del isotipo monocromo las dos marcas de la pantalla de arranque (claro y oscuro);
//   - lleva la firma de quien hizo la app (marvs, en design/brand/marvs) tal cual a la web y
//     a la app móvil (el nombre suelto, en la app, como trazo).
// Para adoptar un kit nuevo: copiarlo a design/brand/vN y cambiar KIT aquí.
//   node tools/brand/build.mjs           escribe los archivos
//   node tools/brand/build.mjs --check   falla si no están al día
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const KIT = 'design/brand/v3';
const root = new URL('../../', import.meta.url);
const check = process.argv.includes('--check');

function pathData(file) {
  const svg = readFileSync(new URL(`${KIT}/masters/${file}`, root), 'utf8');
  const d = /\sd="([^"]+)"/.exec(svg)?.[1];
  if (!d) throw new Error(`${file}: no se encontró el trazo.`);
  // Solo los comandos absolutos que usa el kit; cualquier otro exige ampliar los lectores.
  if (/[^MQLZ0-9.,\s-]/.test(d)) throw new Error(`${file}: el trazo usa comandos que el lector no admite.`);
  return d.replace(/\s+/g, ' ').trim();
}

/** Recuadro exacto de un trazo M/Q/L/Z (los puntos de control de una curva pueden quedar fuera). */
function bounds(d) {
  const tokens = d.match(/[MLQZ]|-?\d*\.?\d+/g);
  let i = 0;
  let command;
  let current = [0, 0];
  const xs = [];
  const ys = [];
  const add = (x, y) => {
    xs.push(x);
    ys.push(y);
  };
  const num = () => Number(tokens[i++]);
  while (i < tokens.length) {
    if (/[MLQZ]/.test(tokens[i])) command = tokens[i++];
    if (command === 'Z') continue;
    if (command === 'M' || command === 'L') {
      current = [num(), num()];
      add(...current);
      command = 'L';
    } else if (command === 'Q') {
      const [p0x, p0y] = current;
      const c = [num(), num()];
      const e = [num(), num()];
      add(...e);
      // Extremos de la curva en cada eje: t = (p0 - c) / (p0 - 2c + e).
      for (const [axis, p0, p1, p2] of [[0, p0x, c[0], e[0]], [1, p0y, c[1], e[1]]]) {
        const denominator = p0 - 2 * p1 + p2;
        if (denominator === 0) continue;
        const t = (p0 - p1) / denominator;
        if (t <= 0 || t >= 1) continue;
        const value = (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t ** 2 * p2;
        if (axis === 0) xs.push(value);
        else ys.push(value);
      }
      current = e;
    }
  }
  const round = (v) => Math.round(v * 100) / 100;
  const [minX, maxX] = [Math.min(...xs), Math.max(...xs)];
  const [minY, maxY] = [Math.min(...ys), Math.max(...ys)];
  return { x: round(minX), y: round(minY), width: round(maxX - minX), height: round(maxY - minY) };
}

const marks = {
  wordmark: pathData('wordmark-ink.svg'),
  isotype: pathData('isotype-ink.svg'),
};

const dart = `// GENERADO por tools/brand/build.mjs desde ${KIT}/masters. No editar a mano.
// Trazos (M, Q, L, Z absolutos, relleno par-impar) sin margen: el widget calcula el recuadro.

const wordmarkPathData = '${marks.wordmark}';

const isotypePathData = '${marks.isotype}';
`;

const ts = `// GENERADO por tools/brand/build.mjs desde ${KIT}/masters. No editar a mano.
// Trazos con relleno par-impar y su recuadro exacto, para dibujar el logo con \`currentColor\`.

export interface BrandMark {
  d: string
  viewBox: string
  width: number
  height: number
}

${Object.entries(marks)
  .map(([name, d]) => {
    const b = bounds(d);
    return `export const ${name}: BrandMark = {
  d: '${d}',
  viewBox: '${b.x} ${b.y} ${b.width} ${b.height}',
  width: ${b.width},
  height: ${b.height},
}`;
  })
  .join('\n\n')}
`;

// Los accesorios de temporada, en capas con su propio color sobre la p. Van en su propio archivo
// para que la web solo los descargue cuando hay una temporada puesta.
const seasonLayers = (() => {
  const file = readFileSync(new URL(`${KIT}/integration/web/brand-v3.generated.ts`, root), 'utf8');
  const { seasons } = JSON.parse(file.slice(file.indexOf('{'), file.lastIndexOf('}') + 1));
  for (const [id, layers] of Object.entries(seasons)) {
    for (const { d, color } of layers) {
      if (/[^MQLZ0-9.,\s-]/.test(d)) throw new Error(`Temporada ${id}: el trazo usa comandos que el lector no admite.`);
      if (!/^#[0-9A-F]{6}$/i.test(color)) throw new Error(`Temporada ${id}: color inesperado (${color}).`);
    }
  }
  return seasons;
})();
// Un decimal sobra: la p mide unas 400 unidades de alto y se dibuja a 32–52 px. Con tres pesaban casi el doble.
const tenth = (d) => d.replace(/-?\d*\.\d+/g, (v) => String(Math.round(v * 10) / 10));
const seasonsTs = `// GENERADO por tools/brand/build.mjs desde ${KIT}/integration/web. No editar a mano.
// Accesorios de temporada sobre la p, de atrás hacia delante, con sus propios colores y relleno
// par-impar. Están en coordenadas del isotipo; en el logotipo bajan \`wordmarkShift\`.

export const wordmarkShift = 112

export const seasonLayers: Record<string, readonly { d: string; color: string }[]> = {
${Object.entries(seasonLayers)
  .map(([id, layers]) => `  ${id}: [\n${layers.map(({ d, color }) => `    { color: '${color}', d: '${tenth(d.trim())}' },`).join('\n')}\n  ],`)
  .join('\n')}
}
`;

// ---------------------------------------------------------------- la firma de marvs
const MARVS = 'design/brand/marvs';
/** Los trazos de un SVG en uno solo, con los `translate` y `scale` de sus grupos ya aplicados. */
function flatten(file) {
  const svg = readFileSync(new URL(`${MARVS}/${file}`, root), 'utf8');
  const stack = [[1, 0, 0]]; // escala, x, y
  const within = (tag) => {
    const [scale, x, y] = stack.at(-1);
    const transform = /transform="([^"]*)"/.exec(tag)?.[1] ?? '';
    if (transform.replace(/translate\([^)]*\)|scale\([^)]*\)|\s/g, '')) throw new Error(`${file}: transformación no admitida.`);
    const [dx = 0, dy = 0] = (/translate\(([^)]*)\)/.exec(transform)?.[1] ?? '').split(/[\s,]+/).filter(Boolean).map(Number);
    const factor = Number(/scale\(([^)]*)\)/.exec(transform)?.[1] ?? 1);
    return [scale * factor, x + dx * scale, y + dy * scale];
  };
  const out = [];
  for (const [tag] of svg.matchAll(/<\/?g\b[^>]*>|<path\b[^>]*>/g)) {
    if (tag === '</g>') stack.pop();
    else if (tag.startsWith('<g')) stack.push(within(tag));
    else {
      const [scale, dx, dy] = within(tag);
      const d = /\sd="([^"]+)"/.exec(tag)[1];
      if (/[^MLHVCQZ0-9.,\s-]/.test(d)) throw new Error(`${file}: el trazo usa comandos que el lector no admite.`);
      const at = (v, offset) => String(Math.round((v * scale + offset) * 10) / 10);
      let [px, py] = [0, 0];
      for (const [, command, rest] of d.matchAll(/([MLHVCQZ])([^MLHVCQZ]*)/g)) {
        const n = (rest.match(/-?\d*\.?\d+/g) ?? []).map(Number);
        if (command === 'Z') {
          out.push('Z');
          continue;
        }
        // H y V pasan a L: el lector de la app solo conoce puntos completos.
        const points = command === 'H' ? n.flatMap((x) => [x, py]) : command === 'V' ? n.flatMap((y) => [px, y]) : n;
        [px, py] = points.slice(-2);
        out.push(command === 'H' || command === 'V' ? 'L' : command, ...points.map((v, i) => at(v, i % 2 ? dy : dx)));
      }
    }
  }
  const [width, height] = /viewBox="0 0 ([\d.]+) ([\d.]+)"/.exec(svg).slice(1).map(Number);
  return { d: out.join(' '), width, height };
}
const signature = flatten('marvs-nombre-claro.svg');
const marvsDart = `// GENERADO por tools/brand/build.mjs desde ${MARVS}. No editar a mano.
// La firma de quien hizo la app, con el lienzo de su SVG original (relleno par-impar).

const marvsWidth = ${signature.width}.0, marvsHeight = ${signature.height}.0;
const marvsPathData = '${signature.d}';
`;

const outputs = [
  ['apps/mobile/lib/core/brand/brand_paths.g.dart', dart],
  ['apps/mobile/lib/core/brand/marvs_paths.g.dart', marvsDart],
  ['apps/web/src/assets/brand.generated.ts', ts],
  ['apps/web/src/assets/brandSeasons.generated.ts', seasonsTs],
];

// ---------------------------------------------------------------- archivos del kit
const res = 'apps/mobile/android/app/src/main/res';
const copies = [
  ['android/pisto_foreground.xml', `${res}/drawable/pisto_foreground.xml`],
  ['android/pisto_monochrome.xml', `${res}/drawable/pisto_monochrome.xml`],
  ['android/pisto_background.xml', `${res}/drawable/pisto_background.xml`],
  ['android/pisto_adaptive_api26.xml', `${res}/mipmap-anydpi-v26/ic_launcher.xml`],
  ['android/pisto_adaptive_api33.xml', `${res}/mipmap-anydpi-v33/ic_launcher.xml`],
  ...['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'].map((d) => [
    `android/legacy/${d}/ic_launcher.png`,
    `${res}/mipmap-${d}/ic_launcher.png`,
  ]),
  ['web/favicon.ico', 'apps/web/public/favicon.ico'],
  ['web/favicon.svg', 'apps/web/public/favicon.svg'],
  ['web/icon-180.png', 'apps/web/public/apple-touch-icon.png'],
];
const kitFile = (name) => readFileSync(new URL(`${KIT}/${name}`, root));
const files = copies.map(([from, to]) => [to, kitFile(from)]);
const marvs = (name) => readFileSync(new URL(`${MARVS}/marvs-${name}`, root));
for (const ground of ['claro', 'oscuro']) {
  for (const name of ['nombre', 'principal']) files.push([`apps/web/public/marvs/${name}-${ground}.svg`, marvs(`${name}-${ground}.svg`)]);
  files.push([`apps/mobile/assets/marvs/principal-${ground}.png`, marvs(`principal-${ground}.png`)]);
}
const tokens = JSON.parse(readFileSync(new URL('design/tokens.json', root), 'utf8'));

// Iconos de temporada del launcher: la misma familia con el sufijo de la temporada
// (ic_launcher_navidad, pisto_foreground_navidad…), para los activity-alias que la app
// enciende según la fecha (ver AppIconSwitcher.kt). Solo cambian el frente y los PNG
// heredados: el fondo y el monocromo (icono temático) son los de la marca base.
const seasonIds = Object.keys(tokens.seasons).filter((key) => !key.startsWith('$'));
for (const id of seasonIds) {
  const dir = `seasons/${id}/android`;
  if (!existsSync(new URL(`${KIT}/${dir}`, root))) throw new Error(`El kit no trae el icono de la temporada ${id}.`);
  for (const shared of ['pisto_background.xml', 'pisto_monochrome.xml']) {
    if (!kitFile(`${dir}/${shared}`).equals(kitFile(`android/${shared}`))) {
      throw new Error(`${dir}/${shared} ya no es el de la marca base: hay que copiarlo con sufijo también.`);
    }
  }
  files.push([`${res}/drawable/pisto_foreground_${id}.xml`, kitFile(`${dir}/pisto_foreground.xml`)]);
  for (const [api, folder] of [['26', 'mipmap-anydpi-v26'], ['33', 'mipmap-anydpi-v33']]) {
    const xml = kitFile(`${dir}/pisto_adaptive_api${api}.xml`).toString('utf8');
    if (!xml.includes('@drawable/pisto_foreground"')) throw new Error(`${dir}/pisto_adaptive_api${api}.xml cambió de forma.`);
    files.push([
      `${res}/${folder}/ic_launcher_${id}.xml`,
      Buffer.from(xml.replace('@drawable/pisto_foreground"', `@drawable/pisto_foreground_${id}"`)),
    ]);
  }
  for (const d of ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
    files.push([`${res}/mipmap-${d}/ic_launcher_${id}.png`, kitFile(`${dir}/legacy/${d}/ic_launcher.png`)]);
  }
}

// Marca de la pantalla de arranque: la capa monocromática (blanca) con el color de la marca.
const monochrome = kitFile('android/pisto_monochrome.xml').toString('utf8');
if (!monochrome.includes('android:fillColor="#FFFFFF"')) {
  throw new Error('pisto_monochrome.xml ya no es blanco: revisa cómo se deriva la marca de arranque.');
}
const splash = (hex) => Buffer.from(monochrome.replaceAll('android:fillColor="#FFFFFF"', `android:fillColor="${hex.toUpperCase()}"`));
files.push([`${res}/drawable/pisto_splash_mark.xml`, splash(tokens.brand.ink)]);
files.push([`${res}/drawable-night/pisto_splash_mark.xml`, splash(tokens.brand.light)]);

for (const [path, content] of outputs) files.push([path, Buffer.from(content)]);

// Los textos se comparan sin tener en cuenta el fin de línea (Windows/Linux); lo binario, exacto.
const isText = (path) => /\.(xml|svg|dart|ts)$/.test(path);
const normal = (buffer, path) => (isText(path) ? Buffer.from(buffer.toString('utf8').replace(/\r\n/g, '\n')) : buffer);

let stale = 0;
for (const [path, content] of files) {
  const url = new URL(path, root);
  const current = existsSync(url) ? readFileSync(url) : null;
  const same = current !== null && normal(current, path).equals(normal(content, path));
  if (same) continue;
  if (check) {
    console.error(`Desactualizado: ${path}. Ejecuta \`npm run brand\`.`);
    stale++;
  } else {
    mkdirSync(dirname(fileURLToPath(url)), { recursive: true });
    writeFileSync(url, content);
    console.log(`Escrito ${path}`);
  }
}
if (check) {
  if (stale) process.exit(1);
  console.log('Marca al día.');
}
