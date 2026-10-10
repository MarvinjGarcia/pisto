// Genera, desde design/tokens.json, los archivos de tokens de la web y del móvil.
//   node tools/design-tokens/build.mjs           escribe los archivos
//   node tools/design-tokens/build.mjs --check   falla si no están al día
import { existsSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url);
const tokens = JSON.parse(readFileSync(new URL('design/tokens.json', root), 'utf8'));
const check = process.argv.includes('--check');

const kebab = (name) => name.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);
const keys = Object.keys(tokens.color.light);
for (const theme of ['light', 'dark']) {
  const mine = Object.keys(tokens.color[theme]).sort().join();
  if (mine !== [...keys].sort().join()) throw new Error(`El tema ${theme} no tiene los mismos colores que el claro.`);
}

// ---------------------------------------------------------------- CSS (web)
// Los nombres `--color-*` son los que ya usa la web; los nuevos se añaden al final.
const legacy = {
  bg: 'bg',
  surface: 'surface',
  'surface-muted': 'surfaceMuted',
  text: 'text',
  muted: 'textMuted',
  border: 'line',
  'input-border': 'lineStrong',
  primary: 'action',
  'primary-hover': 'actionHover',
  accent: 'actionText',
  active: 'actionSoft',
  danger: 'negative',
  'on-primary': 'onAction',
  'chart-income': 'income',
  'chart-expense': 'expense',
};
const extra = ['income', 'negative', 'actionText', 'toastBg', 'toastText', 'toastAction'];

function cssTheme(theme) {
  const c = tokens.color[theme];
  const lines = [];
  for (const [name, key] of Object.entries(legacy)) lines.push(`  --color-${name}: ${c[key]};`);
  for (const key of extra) lines.push(`  --color-${kebab(key)}: ${c[key]};`);
  tokens.chart.categorical[theme].forEach((hex, i) => lines.push(`  --color-chart-${i + 1}: ${hex};`));
  lines.push(`  --color-chart-other: ${tokens.chart.other[theme]};`);
  return lines.join('\n');
}

const css = `/* GENERADO por tools/design-tokens/build.mjs desde design/tokens.json. No editar a mano. */
:root {
  color-scheme: light;
${cssTheme('light')}
  --font-sans: 'Figtree Variable', ${tokens.font.fallback};
${Object.entries(tokens.radius)
  .map(([name, value]) => `  --radius-${name}: ${value}px;`)
  .join('\n')}
  --motion-fast: ${tokens.motion.fastMs}ms;
  --motion-standard: ${tokens.motion.standardMs}ms;
  --motion-slow: ${tokens.motion.slowMs}ms;
  --ease-standard: cubic-bezier(${tokens.motion.ease.join(', ')});
}
:root[data-theme='dark'] {
  color-scheme: dark;
${cssTheme('dark')}
}
`;

// ---------------------------------------------------------------- Dart (móvil)
const argb = (hex) => `Color(0xFF${hex.slice(1).toUpperCase()})`;
const paletteDart = (theme) =>
  `PistoPalette(\n${keys.map((k) => `    ${k}: ${argb(tokens.color[theme][k])},`).join('\n')}\n  )`;

const dart = `// GENERADO por tools/design-tokens/build.mjs desde design/tokens.json. No editar a mano.
import 'dart:ui';

import 'package:flutter/animation.dart' show Cubic;

/// Colores de un tema (claro u oscuro) de Pisto.
class PistoPalette {
  const PistoPalette({
${keys.map((k) => `    required this.${k},`).join('\n')}
  });
  final Color ${keys.join(', ')};

  static PistoPalette lerp(PistoPalette a, PistoPalette b, double t) => PistoPalette(
${keys.map((k) => `    ${k}: Color.lerp(a.${k}, b.${k}, t)!,`).join('\n')}
  );
}

abstract final class PistoTokens {
  static const light = ${paletteDart('light')};
  static const dark = ${paletteDart('dark')};

  /// Series de las gráficas por categoría (la mayor primero) y el gris de «Otras».
  static const chartLight = [${tokens.chart.categorical.light.map(argb).join(', ')}];
  static const chartDark = [${tokens.chart.categorical.dark.map(argb).join(', ')}];
  static const chartOtherLight = ${argb(tokens.chart.other.light)};
  static const chartOtherDark = ${argb(tokens.chart.other.dark)};

  /// Marca: el logo se dibuja en tinta sobre claro y en «claro» sobre oscuro.
  static const brandInk = ${argb(tokens.brand.ink)};
  static const brandPaper = ${argb(tokens.brand.paper)};
  static const brandLight = ${argb(tokens.brand.light)};
  static const brandDarkBackground = ${argb(tokens.brand.darkBackground)};

  static const fontFamily = '${tokens.font.family}';
${Object.entries(tokens.radius)
  .map(([name, value]) => `  static const radius${name[0].toUpperCase()}${name.slice(1)} = ${value}.0;`)
  .join('\n')}
  static const motionFast = Duration(milliseconds: ${tokens.motion.fastMs});
  static const motionStandard = Duration(milliseconds: ${tokens.motion.standardMs});
  static const motionSlow = Duration(milliseconds: ${tokens.motion.slowMs});
  static const motionEase = Cubic(${tokens.motion.ease.join(', ')});
}
`;

const outputs = [
  ['apps/web/src/assets/tokens.generated.css', css],
  ['apps/mobile/lib/core/theme/tokens.g.dart', dart],
];

let stale = 0;
for (const [path, content] of outputs) {
  const url = new URL(path, root);
  const current = existsSync(url) ? readFileSync(url, 'utf8').replace(/\r\n/g, '\n') : null;
  if (check) {
    if (current !== content) {
      console.error(`Desactualizado: ${path}. Ejecuta \`npm run tokens\`.`);
      stale++;
    }
  } else if (current !== content) {
    writeFileSync(url, content);
    console.log(`Escrito ${path}`);
  }
}
if (check) {
  if (stale) process.exit(1);
  console.log('Tokens al día.');
}
