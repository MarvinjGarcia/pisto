// Extrae los trazos del logotipo y del isotipo (design/brand/v1/masters) y genera, para
// la app móvil y para la web, constantes con el trazo y su recuadro exacto.
//   node tools/brand/build.mjs           escribe los archivos
//   node tools/brand/build.mjs --check   falla si no están al día
import { existsSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url);
const check = process.argv.includes('--check');

function pathData(file) {
  const svg = readFileSync(new URL(`design/brand/v1/masters/${file}`, root), 'utf8');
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

const dart = `// GENERADO por tools/brand/build.mjs desde design/brand/v1/masters. No editar a mano.
// Trazos (M, Q, L, Z absolutos, relleno par-impar) sin margen: el widget calcula el recuadro.

const wordmarkPathData = '${marks.wordmark}';

const isotypePathData = '${marks.isotype}';
`;

const ts = `// GENERADO por tools/brand/build.mjs desde design/brand/v1/masters. No editar a mano.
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

const outputs = [
  ['apps/mobile/lib/core/brand/brand_paths.g.dart', dart],
  ['apps/web/src/assets/brand.generated.ts', ts],
];
let stale = 0;
for (const [path, content] of outputs) {
  const url = new URL(path, root);
  const current = existsSync(url) ? readFileSync(url, 'utf8').replace(/\r\n/g, '\n') : null;
  if (check) {
    if (current !== content) {
      console.error(`Desactualizado: ${path}. Ejecuta \`npm run brand\`.`);
      stale++;
    }
  } else if (current !== content) {
    writeFileSync(url, content);
    console.log(`Escrito ${path}`);
  }
}
if (check) {
  if (stale) process.exit(1);
  console.log('Marca al día.');
}
