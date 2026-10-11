# Arquitectura web y tema

La web es Vue 3 (`<script setup>`, TypeScript) con Pinia, vue-router y Vite. Reka UI da los
componentes accesibles (diálogos, hojas, menús, confirmaciones) y Lucide los iconos. Las gráficas
están dibujadas con SVG/CSS propios (ver «Gráficas»). El diseño sigue el plan `docs/ux/redesign-plan.md`
(fase 10.8) y comparte decisiones con la app móvil: el amarillo es solo color de **acción**, la tinta
marca foco y selección, el ingreso va en verde, el gasto en tinta y el rojo solo para lo negativo.

## Rutas

| Ruta | Pantalla | Notas |
| --- | --- | --- |
| `/` | Landing (`views/HomeView.vue`) | Portada con collage (navegador + teléfono + moneda mordida), tira de categorías, tres funciones con su pantalla al lado, «y además…», cierre en banda de tinta y pie. Con sesión ofrece «Abrir Pisto». Ver «Landing». |
| `/login` | Acceso (`views/LoginView.vue`) | Tres modos: iniciar sesión, crear cuenta y recuperar contraseña (`?modo=registro` / `?modo=recuperar`). |
| `/restablecer` | Contraseña nueva (`views/ResetPasswordView.vue`) | Destino del correo de recuperación; sin sesión temporal muestra «Este enlace ya no sirve». |
| `/dashboard` | Inicio | Saldo total por moneda, tendencia, gasto diario, mes con variación, categorías y cuentas. |
| `/dashboard/transactions` | Movimientos | Lista por día, búsqueda, filtros, detalle, anular con «Deshacer». |
| `/dashboard/statistics` | Estadísticas | Períodos, comparación con el anterior, barras por tramo, categorías. |
| `/dashboard/accounts` | Cuentas | Total por moneda, lista, hoja de alta/edición, archivar. |
| `/dashboard/categories` | Categorías | Gastos/Ingresos, 69 iconos y 16 colores con nombre. |
| `/dashboard/imports` | Importar respaldo | Arrastrar y soltar, revisión y confirmación. Se llega desde el menú, junto a Configuración. |
| `/dashboard/settings` | Configuración | Perfil y espacio; zona horaria y moneda con selector de búsqueda. |

`layouts/WorkspaceLayout.vue` carga la identidad, recuerda el espacio (`pisto.workspace`) y reúne:
lateral plegable agrupado en **Diario** (Inicio, Movimientos, Estadísticas) y **Gestionar**
(Cuentas, Categorías) con Configuración y plegar al pie; menú de cuenta (nombre, correo, espacio
si hay más de uno, tema, cerrar sesión); paleta de comandos `Ctrl/Cmd + K`; barra inferior en móvil
con el «+» central; y el panel de registro de movimientos. El selector de espacio solo aparece con
más de un espacio. El cambio de espacio desmonta el módulo para cancelar peticiones anteriores y
no conservar datos del otro espacio. La cabecera pública (logo, tema, «Ingresar») solo se ve en la
landing y en el acceso (`App.vue`).

Cada módulo vive en `src/modules/finance/<nombre>` con carga diferida; el resumen está en
`src/views/DashboardView.vue`. Los módulos obtienen el espacio con `useWorkspace()` y el perfil con
`useProfile()`; el backend sigue siendo la autoridad para permisos y aislamiento.

Para añadir un módulo: crear su carpeta y vista, registrar una ruta hija y añadir su entrada a
`layouts/navigation.ts` (alimenta el lateral, «Más» y la paleta). Los componentes de una sola
pantalla pueden vivir junto a ella; los compartidos, en `src/components` y `src/lib`.

## Estado compartido (Pinia)

- `ui`: lateral plegado (`pisto.sidebar`), paleta, hoja «Más», hoja de movimiento y dos contadores:
  `dataVersion` (algo cambió: las pantallas se refrescan **en segundo plano**, y si falla se conserva
  lo que se ve) y `profileVersion` (cambió el nombre visible: el layout relee el perfil sin pantalla
  de carga). Es el equivalente de `onDataChanged` en la app móvil.
- `toasts`: avisos en una región `aria-live`; los errores no desaparecen solos; los que llevan acción
  («Deshacer») duran 7 s.
- `confirm`: `useConfirm()` devuelve una promesa; sustituye a `window.confirm` con un diálogo propio
  (`components/ui/ConfirmDialog.vue`). Acciones destructivas: tono `danger`.
- `theme`, `auth` (sesión de Supabase; `sendPasswordReset`, `updatePassword`).

Preferencias del navegador (no financieras, con `try/catch` por si el almacenamiento no existe):
`money-manager.theme`, `pisto.sidebar`, `pisto.workspace`, `pisto.hideBalances`,
`pisto.lastAccount.<espacio>`.

## Dinero y fechas

Los importes viajan y se calculan siempre como `bigint` en unidades menores; **nunca `number`**. Solo
se formatean para mostrar (`lib/money.ts`: `formatAmount` → «L 1,250.00», «−$12.00», cada moneda por
separado). El conteo animado de cifras (`composables/useCountUp.ts`) muestra fracciones exactas y
termina en el valor exacto. Los gráficos usan razones calculadas con enteros (`lib/chartMath.ts`).
Guardar un movimiento o una cuenta usa un `operationId` fijado al abrir el formulario, de modo que
reintentar tras una respuesta dudosa no duplica nada.

## Gráficas

Hechas a mano con SVG y CSS (`components/charts`): línea de tendencia, barras diarias, ingresos y
gastos por tramo, anillo por categoría y desglose. **Desviación del plan:** el plan hablaba de
ECharts; con estas cinco formas no compensa su peso, y las propias gráficas dan lo que se pedía
(consultar un valor con puntero o flechas, vista de tabla, sin depender solo del color, animación
que respeta «reducir movimiento»). Si algún día se necesitan más tipos, se valorará Unovis o ECharts
importados por módulos.

## Landing

Todo lo que parece captura es la interfaz real con datos inventados (`components/landing/sample.ts`):
`ProductMock` (Inicio), `PhoneMock` (la hoja «Nuevo movimiento» a 360 px reducida con `transform`),
`MovementsShot`, `AccountsShot`, `StatsShot` y `CategoryStrip`. Son decorativas (`aria-hidden` +
`inert`): el texto de la página cuenta lo mismo y nada de ellas entra en el orden de tabulación.
`BiteCoin` es la ilustración de marca: la moneda con una mordida, como la «o» del logotipo, dibujada con
los colores del tema (en la banda de cierre se invierte). Las notas «a mano» usan Caveat 600 reducida
al latín español (≈16 KB, `assets/fonts/caveat-600-subset.woff2`, licencia OFL en `CAVEAT-OFL.txt`); es
la única fuente aparte de Figtree y solo se descarga en la landing. Ninguna imagen es un archivo: todo
es SVG/CSS, así que respeta el tema claro/oscuro y no pesa en la red. Para regenerar capturas de la
landing: `node tools/ux-audit/web/landing.mjs <etiqueta>`.

## Piezas reutilizables

`components/ui`: `SideSheet` (panel lateral en escritorio y hoja inferior en móvil), `RowMenu` (el
«⋯» de una fila), `SearchSelect` (combobox con búsqueda sin tildes ni mayúsculas, para zona horaria
y moneda), `SegmentedControl`, `EmptyState`, `BalanceFigure`, `ConfirmDialog`, `ToastRegion`.
`components`: `MovementRow`, `MovementDetail`, `MovementFilters`, `MovementSheet`, `AccountSheet`,
`CategorySheet`, `CategoryDot`, `AccountDot`, `PasswordInput`.

Catálogos de datos: `lib/categoryIcons.ts` (69 iconos, **los mismos** que la lista permitida por la
API y que la app móvil; una prueba lo vigila), `lib/categoryPalette.ts` (16 colores con nombre, los
de la app móvil; también vigilado), `lib/accountStyle.ts` (icono y color por tipo de cuenta),
`lib/pickerOptions.ts` (zonas horarias y monedas con `Intl`, solo al abrir el selector).

## Estilos y tema de Pisto

Los tokens de color, tipografía, radios y movimiento salen de `design/tokens.json`; `npm run tokens`
genera `src/assets/tokens.generated.css`, que `theme.css` importa (`npm run tokens:check` lo vigila y
valida los contrastes). **No ejecutar Prettier sobre el archivo generado** (está en
`apps/web/.prettierignore`). La tipografía es Figtree (`@fontsource-variable/figtree`, OFL). El
logotipo es `PistoLogo.vue` (`currentColor`; trazos generados por `npm run brand`).

`assets/main.css` solo importa, en orden: `theme`, `base` (reinicio, formularios, botones `btn`,
foco, `prefers-reduced-motion`), `layout` (estructura, hojas, diálogos, avisos), `components`
(campos, chips, filas, estados vacíos), `charts`, `manage` (cuentas, categorías, importar,
configuración) y `public` (landing y acceso). Usar tokens semánticos (`--color-surface`,
`--color-text`, `--color-muted`, `--color-border`, `--color-primary`, `--color-action-text`,
`--color-danger`, `--color-income`, `--color-negative`…); no introducir colores fijos. Los colores de
las categorías son datos del usuario, no del tema.

`src/stores/theme.ts` controla Claro/Oscuro/Sistema (`localStorage` `money-manager.theme`);
`index.html` lo aplica antes del primer pintado. El tema se cambia desde el menú de cuenta, la
paleta de comandos y la cabecera pública (`ThemeControl`: un botón de icono —luna en claro, sol en
oscuro— que alterna entre claro y oscuro; «Sistema» queda en el menú de cuenta); Configuración ya no
lo repite.

## Movimiento y accesibilidad

- Toda animación se apaga con `prefers-reduced-motion` (regla global en `base.css`; en la maqueta
  de la landing, además, se quitan los retardos). El conteo de cifras no anima si se pide reducir.
- Recorrido completo con teclado: foco visible en tinta, saltar al contenido, diálogos con foco
  atrapado y devuelto, menús y selectores con flechas, Enter y Esc.
- Campos con mensaje de error enlazado (`aria-invalid`, `aria-describedby`) y foco al primero con
  error; mensajes de estado en regiones `role="status"/"alert"`.
- Objetivos táctiles de 44 px; contrastes validados por `tokens:check`.

## Peso

Presupuesto medido con `npm run bundle:check` (parte de `npm run check`, después de `build`; mide los
archivos de `apps/web/dist` con gzip): **carga inicial ≤ 170 KB** (HTML, JS precargado y CSS de la
primera pantalla) y **total ≤ 300 KB**. Medido el 2026-10-10: inicial ≈ 136 KB, total ≈ 225 KB en
43 archivos (el bloque compartido con Vue, router, Pinia y Supabase pesa ≈ 91 KB gzip; las pantallas
se cargan bajo demanda). Si se supera, el script indica qué ajustar (¿una librería nueva, un icono
de más?).

## Pruebas

`vitest` + `@vue/test-utils` + jsdom (`npm run test --workspace @money-manager/web`). Cada pantalla
tiene su prueba (`Dashboard`, `Transactions`, `StatisticsView`, `Accounts`, `Categories`, `Imports`,
`Settings`, `Login`, `ResetPassword`, `Home`, `Layout`) además de las de librería (`money`,
`format`, `statistics`, `movementView`, `pickerOptions`, `categoryIcons`, `categoryPalette`…).
Para las capturas de revisión (no se versionan): `node tools/ux-audit/web/capture.mjs <etiqueta>`
(ver `tools/ux-audit/README.md`).

## Estadísticas y configuración

Estadísticas agrega en backend y no mezcla monedas; Configuración persiste perfil y espacio mediante
endpoints protegidos. Contratos y límites: `docs/statistics-settings.md`.

## Recuperación de contraseña

`/login?modo=recuperar` envía el enlace con `resetPasswordForEmail` (la respuesta es la misma exista
o no el correo). El correo lleva a `/restablecer`, donde Supabase deja una sesión temporal;
`updateUser({ password })` guarda la nueva y entra al espacio. **Requisito de configuración:** añadir
`<origen de la web>/restablecer` a las *Redirect URLs* de Supabase Auth (además de `pisto://auth-callback`
para la app móvil).
