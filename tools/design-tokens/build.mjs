// Genera, desde design/tokens.json, los archivos de tokens de la web y del móvil.
//   node tools/design-tokens/build.mjs           escribe los archivos
//   node tools/design-tokens/build.mjs --check   falla si no están al día
import { existsSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url);
const tokens = JSON.parse(readFileSync(new URL('design/tokens.json', root), 'utf8'));
const check = process.argv.includes('--check');

const kebab = (name) => name.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);
const entries = (object) => Object.entries(object).filter(([key]) => !key.startsWith('$'));
const themes = entries(tokens.themes);
const seasons = entries(tokens.seasons);
const base = tokens.themes[tokens.defaultTheme];
if (!base) throw new Error(`El tema por defecto «${tokens.defaultTheme}» no existe.`);
const keys = Object.keys(base.light);
for (const [id, theme] of themes) {
  for (const mode of ['light', 'dark']) {
    const mine = Object.keys(theme[mode]).sort().join();
    if (mine !== [...keys].sort().join()) throw new Error(`El tema ${id}/${mode} no tiene los mismos colores que ${tokens.defaultTheme}/light.`);
  }
}
// Las temporadas solo cambian la familia del color de acción, igual en todas.
const accentKeys = Object.keys(seasons[0][1].light);
for (const [id, season] of seasons) {
  for (const mode of ['light', 'dark']) {
    const mine = Object.keys(season[mode]).sort().join();
    if (mine !== [...accentKeys].sort().join()) throw new Error(`La temporada ${id}/${mode} no cambia los mismos colores que las demás.`);
    for (const key of accentKeys) if (!keys.includes(key)) throw new Error(`La temporada ${id} usa un color desconocido: ${key}.`);
  }
  if (!season.easter && !(season.from && season.to)) throw new Error(`La temporada ${id} no dice cuándo se activa.`);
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

function cssColors(c, { charts = null } = {}) {
  const lines = [];
  for (const [name, key] of Object.entries(legacy)) if (key in c) lines.push(`  --color-${name}: ${c[key]};`);
  for (const key of extra) if (key in c) lines.push(`  --color-${kebab(key)}: ${c[key]};`);
  if (charts) {
    tokens.chart.categorical[charts].forEach((hex, i) => lines.push(`  --color-chart-${i + 1}: ${hex};`));
    lines.push(`  --color-chart-other: ${tokens.chart.other[charts]};`);
  }
  return lines.join('\n');
}
const cssTheme = (mode) => cssColors(base[mode], { charts: mode });

// Otros temas y las temporadas, por atributo en <html> (los pone stores/theme.ts).
const cssVariants = [
  ...themes
    .filter(([id]) => id !== tokens.defaultTheme)
    .flatMap(([id, theme]) => [
      `:root[data-palette='${id}'] {\n${cssColors(theme.light)}\n}`,
      `:root[data-palette='${id}'][data-theme='dark'] {\n${cssColors(theme.dark)}\n}`,
    ]),
  ...seasons.flatMap(([id, season]) => [
    `:root[data-season='${id}'] {\n${cssColors(season.light)}\n}`,
    `:root[data-season='${id}'][data-theme='dark'] {\n${cssColors(season.dark)}\n}`,
  ]),
].join('\n');

const css = `/* GENERADO por tools/design-tokens/build.mjs desde design/tokens.json. No editar a mano. */
:root {
  color-scheme: light;
${cssTheme('light')}
  --font-sans: '${tokens.font.family} Variable', ${tokens.font.fallback};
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
${cssVariants}
`;

// ---------------------------------------------------------------- TypeScript (web)
// Lo que el selector de Apariencia necesita: nombres, fechas y los colores de las vistas previas.
// El resto de los colores vive solo en el CSS.
const previewKeys = ['bg', 'surface', 'line', 'text', 'textMuted', 'income', 'action', 'onAction'];
const seasonPreviewKeys = ['action', 'onAction'];
const pick = (colors, wanted) => `{ ${wanted.map((k) => `${k}: '${colors[k]}'`).join(', ')} }`;
const tsString = (text) => `'${text.replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
const ts = `// GENERADO por tools/design-tokens/build.mjs desde design/tokens.json. No editar a mano.

export interface PreviewColors {
${previewKeys.map((k) => `  ${k}: string`).join('\n')}
}
export interface AccentColors {
${seasonPreviewKeys.map((k) => `  ${k}: string`).join('\n')}
}
export interface PistoTheme {
  id: string
  name: string
  description: string
  light: PreviewColors
  dark: PreviewColors
}
/** Una temporada con fechas fijas (mes y día; pueden cruzar el año) o que va con la Pascua. */
export type PistoSeason = {
  id: string
  name: string
  description: string
  light: AccentColors
  dark: AccentColors
} & (
  | { from: readonly [number, number]; to: readonly [number, number]; easter?: undefined }
  | { easter: { before: number; after: number } }
)

export const defaultTheme = ${tsString(tokens.defaultTheme)}

export const themes: readonly PistoTheme[] = [
${themes
  .map(
    ([id, theme]) => `  {
    id: ${tsString(id)},
    name: ${tsString(theme.name)},
    description: ${tsString(theme.description)},
    light: ${pick(theme.light, previewKeys)},
    dark: ${pick(theme.dark, previewKeys)},
  },`,
  )
  .join('\n')}
]

export const seasons: readonly PistoSeason[] = [
${seasons
  .map(
    ([id, season]) => `  {
    id: ${tsString(id)},
    name: ${tsString(season.name)},
    description: ${tsString(season.description)},
${
  season.easter
    ? `    easter: { before: ${season.easter.before}, after: ${season.easter.after} },`
    : `    from: [${season.from.split('-').map(Number).join(', ')}],
    to: [${season.to.split('-').map(Number).join(', ')}],`
}
    light: ${pick(season.light, seasonPreviewKeys)},
    dark: ${pick(season.dark, seasonPreviewKeys)},
  },`,
  )
  .join('\n')}
]
`;

// ---------------------------------------------------------------- Dart (móvil)
const argb = (hex) => `Color(0xFF${hex.slice(1).toUpperCase()})`;
const paletteDart = (colors, indent = '    ') =>
  `PistoPalette(\n${keys.map((k) => `${indent}${k}: ${argb(colors[k])},`).join('\n')}\n${indent.slice(2)})`;
const accentDart = (colors, indent = '      ') =>
  `PistoAccent(\n${accentKeys.map((k) => `${indent}${k}: ${argb(colors[k])},`).join('\n')}\n${indent.slice(2)})`;
const dartString = (text) => `'${text.replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
const monthDay = (text) => text.split('-').map(Number);
const themesDart = themes
  .map(
    ([id, theme]) => `    PistoThemeTokens(
      id: ${dartString(id)},
      name: ${dartString(theme.name)},
      description: ${dartString(theme.description)},
      light: ${paletteDart(theme.light, '        ')},
      dark: ${paletteDart(theme.dark, '        ')},
    ),`,
  )
  .join('\n');
const seasonsDart = seasons
  .map(([id, season]) => {
    const when = season.easter
      ? `      easterBefore: ${season.easter.before},\n      easterAfter: ${season.easter.after},`
      : `      fromMonth: ${monthDay(season.from)[0]},\n      fromDay: ${monthDay(season.from)[1]},\n      toMonth: ${monthDay(season.to)[0]},\n      toDay: ${monthDay(season.to)[1]},`;
    return `    PistoSeasonTokens(
      id: ${dartString(id)},
      name: ${dartString(season.name)},
      description: ${dartString(season.description)},
${when}
      light: ${accentDart(season.light, '        ')},
      dark: ${accentDart(season.dark, '        ')},
    ),`;
  })
  .join('\n');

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

/// La familia del color de acción que cambia una temporada.
class PistoAccent {
  const PistoAccent({
${accentKeys.map((k) => `    required this.${k},`).join('\n')}
  });
  final Color ${accentKeys.join(', ')};

  /// [palette] con esta familia de acción en lugar de la suya.
  PistoPalette apply(PistoPalette palette) => PistoPalette(
${keys.map((k) => `    ${k}: ${accentKeys.includes(k) ? k : `palette.${k}`},`).join('\n')}
  );
}

/// Un tema: los mismos papeles de color, en claro y en oscuro.
class PistoThemeTokens {
  const PistoThemeTokens({
    required this.id,
    required this.name,
    required this.description,
    required this.light,
    required this.dark,
  });
  final String id, name, description;
  final PistoPalette light, dark;
}

/// Una temporada: cuándo se activa y qué acento pone sobre el tema elegido.
/// O tiene fechas fijas (de [fromMonth]/[fromDay] a [toMonth]/[toDay], que
/// pueden cruzar el año), o va con la Pascua ([easterBefore] días antes y
/// [easterAfter] después del Domingo de Resurrección).
class PistoSeasonTokens {
  const PistoSeasonTokens({
    required this.id,
    required this.name,
    required this.description,
    required this.light,
    required this.dark,
    this.fromMonth,
    this.fromDay,
    this.toMonth,
    this.toDay,
    this.easterBefore,
    this.easterAfter,
  });
  final String id, name, description;
  final PistoAccent light, dark;
  final int? fromMonth, fromDay, toMonth, toDay, easterBefore, easterAfter;
}

abstract final class PistoTokens {
  /// El tema por defecto (${tokens.defaultTheme}).
  static const light = ${paletteDart(base.light)};
  static const dark = ${paletteDart(base.dark)};

  static const defaultTheme = ${dartString(tokens.defaultTheme)};

  /// Los temas, en el orden en que se ofrecen.
  static const themes = <PistoThemeTokens>[
${themesDart}
  ];

  /// Las temporadas que se activan solas por fecha.
  static const seasons = <PistoSeasonTokens>[
${seasonsDart}
  ];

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
  ['apps/web/src/assets/themes.generated.ts', ts],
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
