# Diseño de Pisto

- `tokens.json` es la **fuente única** de colores, tipografía, radios y movimiento. No se editan a mano
  los archivos generados:
  - `npm run tokens` genera `apps/web/src/assets/tokens.generated.css` y
    `apps/mobile/lib/core/theme/tokens.g.dart`.
  - `npm run tokens:check` comprueba que estén al día y valida los contrastes (WCAG) de los pares
    definidos en `contrast`. Forma parte de `npm run check`.
- `brand/v1/` es el kit de identidad (logotipo, isotipo, iconos de Android y de la web) y su procedencia.
  No se modifica: si cambia la marca, se crea `v2`. `npm run brand` extrae los trazos de
  `brand/v1/masters` para la app móvil y la web, y `npm run brand:check` los vigila.
- Reglas de uso del logo y límites (el vector es una aproximación trazada; sin comprobación jurídica
  de marca): `brand/v1/README.md` y [ADR 0004](../docs/decisions/0004-name-pisto.md).

## Para cambiar un color

1. Editar el valor en `tokens.json` (en `light` y en `dark`).
2. `npm run tokens`. Si algún par deja de cumplir su contraste, el script lo dice y sale con error.
3. Regenerar capturas con `tools/ux-audit` y revisarlas en claro y oscuro.

La tipografía es **Figtree** (SIL Open Font License). En el móvil vive en
`apps/mobile/assets/fonts` (con su licencia) y en la web llega por `@fontsource-variable/figtree`.
