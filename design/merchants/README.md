# Comercios

Cuando la nota de un ingreso o gasto nombra un comercio conocido, su fila y su recibo muestran el logo en
lugar del icono de la categoría. La categoría no cambia: es solo cómo se dibuja, y no se guarda nada. Una
categoría sin icono propio que se llama como un comercio con logo («Amazon») también lo lleva.

- `merchants.json` es la **fuente única**: `logos` (con su SVG aquí al lado), `icons` (comercios sin logo,
  que llevan un icono del catálogo de categorías sobre el color de la suya) y `common` (cosas corrientes,
  «pizza» o «pollo», también con un icono; solo cuentan si la nota no nombra un comercio).
- `npm run merchants` genera `apps/web/src/assets/merchants.generated.ts`, un SVG por logo en
  `apps/web/public/merchants` (así la web solo baja los que salen en pantalla) y
  `apps/mobile/lib/features/merchants/merchants.g.dart`. `npm run merchants:check` (parte de `npm run check`)
  comprueba que estén al día.
- `cases.json`: notas de ejemplo que las pruebas de las dos apps deben reconocer igual.

## Añadir uno

1. Guarda `<id>.svg`: un solo `<path>` de un color, sin `transform`.
2. Añádelo a `logos`:
   - `color`: el oficial. De él salen el del logo en claro y en oscuro, ajustados hasta 3:1 sobre su cuadro.
   - `light`, `dark`, `tint`: opcionales, si el ajuste automático no queda bien (el amarillo se vuelve
     pardo; el negro, gris apagado). `tint` es el color del que sale el fondo en claro.
   - `side`: opcional, lo que ocupa dentro del cuadro de 100 (54 por omisión). Más para un dibujo muy fino.
   - `words`: cómo sale en una nota o en el aviso del banco, en minúsculas y sin tildes ni signos
     («McDonald's» se lee `mcdonald s`). Con `$` al final debe coincidir completa. Evita las que también
     son otra cosa: `max` o `wendy` a secas son nombres de persona.
3. Añade un caso a `cases.json` y ejecuta `npm run merchants`.

## Procedencia y marcas

Los SVG son de [Simple Icons](https://simpleicons.org) 16.42.0, salvo los que esa versión ya no trae:
`xbox.svg` es de la 12.4.0, y `amazon.svg` y `chatgpt.svg`, de la 13.0.0. Amazon Prime lleva el de Amazon: el
suyo es un rótulo que no se lee a 40 px. `disney-plus.svg` sale
de [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Disney%2B_logo.svg) (dominio público), con sus
trazos juntos en uno. La colección es CC0, pero **los logos siguen siendo marcas de sus dueños** y
algunas publican reglas de uso. Aquí van en un solo color y con el tono ajustado, para uso personal. Antes
de publicar Pisto hay que revisar esas reglas o quitar los que no lo permitan.
