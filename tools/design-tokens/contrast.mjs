// Valida los pares de color de design/tokens.json (WCAG 2.x) en cada tema (claro y
// oscuro) y en cada temporada aplicada sobre cada tema.
// Uso: node tools/design-tokens/contrast.mjs   (sale con 1 si algún par no cumple)
import { readFileSync } from 'node:fs';

const tokens = JSON.parse(readFileSync(new URL('../../design/tokens.json', import.meta.url), 'utf8'));

const channel = (v) => {
  const s = v / 255;
  return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
};
const luminance = (hex) => {
  const n = parseInt(hex.slice(1), 16);
  return 0.2126 * channel((n >> 16) & 255) + 0.7152 * channel((n >> 8) & 255) + 0.0722 * channel(n & 255);
};
export const contrast = (a, b) => {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
};

/** Cada combinación a validar: los temas en claro y oscuro, y cada temporada
 * aplicada sobre cada tema (solo cambia la familia del color de acción). */
export function palettes() {
  const list = [];
  for (const [id, theme] of Object.entries(tokens.themes)) {
    if (id.startsWith('$')) continue;
    for (const mode of ['light', 'dark']) {
      list.push({ label: `${id}/${mode}`, mode, palette: theme[mode] });
      for (const [season, layer] of Object.entries(tokens.seasons)) {
        if (season.startsWith('$')) continue;
        list.push({ label: `${id}+${season}/${mode}`, mode, palette: { ...theme[mode], ...layer[mode] } });
      }
    }
  }
  return list;
}

export function check() {
  const rows = [];
  for (const { label, mode, palette } of palettes()) {
    const run = (pairs, min, kind) => {
      for (const [fg, bg] of pairs) {
        const ratio = contrast(palette[fg], palette[bg]);
        rows.push({ theme: label, kind, pair: `${fg} / ${bg}`, ratio, min, ok: ratio >= min });
      }
    };
    run(tokens.contrast.text, 4.5, 'texto');
    run(tokens.contrast.ui, 3, 'interfaz');
    const { min, relief } = tokens.contrast.series;
    tokens.chart.categorical[mode].forEach((hex, i) => {
      const ratio = contrast(hex, palette.surface);
      rows.push({
        theme: label,
        kind: ratio >= min ? 'serie' : 'serie (con apoyo)',
        pair: `serie ${i + 1} ${hex} / surface`,
        ratio,
        min: ratio >= min ? min : relief,
        ok: ratio >= relief,
      });
    });
    const other = contrast(tokens.chart.other[mode], palette.surface);
    rows.push({ theme: label, kind: 'serie', pair: 'otras / surface', ratio: other, min, ok: other >= min });
  }
  return rows;
}

if (import.meta.url === `file:///${process.argv[1].replace(/\\/g, '/')}`) {
  const rows = check();
  for (const row of rows) {
    console.log(`${row.ok ? 'OK ' : 'FALLA'} ${row.theme.padEnd(22)} ${row.kind.padEnd(17)} ${row.pair.padEnd(34)} ${row.ratio.toFixed(2)} (mín. ${row.min})`);
  }
  const failed = rows.filter((r) => !r.ok);
  console.log(`\n${rows.length} pares, ${failed.length} sin cumplir.`);
  process.exitCode = failed.length ? 1 : 0;
}
