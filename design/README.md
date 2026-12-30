# Diseño de Pisto

- `tokens.json` es la **fuente única** de colores, tipografía, radios y movimiento. No se editan a mano
  los archivos generados:
  - `npm run tokens` genera `apps/web/src/assets/tokens.generated.css`,
    `apps/web/src/assets/themes.generated.ts` y `apps/mobile/lib/core/theme/tokens.g.dart`.
  - `npm run tokens:check` comprueba que estén al día y valida los contrastes (WCAG) de los pares
    definidos en `contrast`. Forma parte de `npm run check`.
- `brand/vN/` son los kits de identidad (logotipo, isotipo, iconos de Android y de la web) y su
  procedencia. **El vigente es `v3`** (el isotipo es la «p» simple, con accesorios de temporada);
  `v2` y `v1` (isotipo = la «o») se conservan como historial. Un kit no se modifica: si cambia la marca, se crea el siguiente. Para adoptarlo:
  copiarlo a `design/brand/vN`, cambiar `KIT` en `tools/brand/build.mjs` y ejecutar `npm run brand`, que
  genera los trazos del móvil y la web (y, para la web, los accesorios de temporada), copia los iconos de Android y los favicons de la web y deriva las
  marcas de la pantalla de arranque. `npm run brand:check` (parte de `npm run check`) vigila que la app
  coincida con el kit.
- `merchants/`: los comercios que se reconocen por la nota de un movimiento, con su logo. `npm run merchants`
  los lleva a las dos apps ([README](merchants/README.md)).
- Reglas de uso del logo y límites (el vector es una aproximación trazada; sin comprobación jurídica
  de marca): `brand/v2/README.md` y [ADR 0004](../docs/decisions/0004-name-pisto.md).

## Para cambiar un color

1. Editar el valor en `tokens.json` (en `light` y en `dark`).
2. `npm run tokens`. Si algún par deja de cumplir su contraste, el script lo dice y sale con error.
3. Regenerar capturas con `tools/ux-audit` y revisarlas en claro y oscuro.

La tipografía del móvil es **Gabarito** (SIL Open Font License), en `apps/mobile/assets/fonts` con
su licencia: cinco pesos fijos (400 a 800) sacados del archivo variable de Google Fonts con fonttools.
La web usa la misma letra, en su archivo variable (`@fontsource-variable/gabarito`).
