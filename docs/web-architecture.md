# Arquitectura web y tema

La web es Vue 3 (`<script setup>`, TypeScript) con Pinia, vue-router y Vite. Reka UI da los
componentes accesibles (diálogos, hojas, menús, confirmaciones) y Lucide los iconos. Las gráficas
están dibujadas con SVG/CSS propios (ver «Gráficas»). El diseño sigue el plan `docs/ux/redesign-plan.md`
(fase 10.8) y comparte decisiones con la app móvil: el amarillo es solo color de **acción**, la tinta
marca foco y selección, el ingreso va en verde, el gasto en tinta y el rojo solo para lo negativo.

## Rutas

| Ruta | Pantalla | Notas |
| --- | --- | --- |
| `/` | Landing (`views/HomeView.vue`) | Portada con la app móvil en un teléfono que anota un café y la moneda mordida; tira de categorías, cuatro funciones con su pantalla al lado (Movimientos, Por confirmar, cuentas, Estadísticas), «también trae», cierre en banda de tinta y pie. Con sesión ofrece «Abrir Pisto». Ver «Landing». |
| `/login` | Acceso (`views/LoginView.vue`) | Tres modos: iniciar sesión, crear cuenta y recuperar contraseña (`?modo=registro` / `?modo=recuperar`). |
| `/restablecer` | Contraseña nueva (`views/ResetPasswordView.vue`) | Destino del correo de recuperación; sin sesión temporal muestra «Este enlace ya no sirve». |
| `/dashboard` | Billetera | Total por moneda, lo que queda del mes, las cuentas como tarjetas (`WalletStack`) y los últimos movimientos de la que va delante; saldo en 30 días. En escritorio, la billetera a un lado y los movimientos al otro. |
| `/dashboard/transactions` | Movimientos | Tarjetas por día, búsqueda, filtros a la vista (tipo, fecha, cuenta, categoría, anulados), totales de lo que se ve o del mes, recibo con corregir, repetir y anular. |
| `/dashboard/pending` | Por confirmar | Los avisos del banco que esperan el visto bueno: lista por día, «Confirmar N listos», revisión al lado de la lista en escritorio y en hoja en lo demás, llaves de «Avisos del banco». Solo para quien puede registrar. |
| `/dashboard/statistics` | Estadísticas | Semana, mes, año, 30/90 días o fechas elegidas; barras de períodos que se tocan, ritmo del gasto contra el período anterior, reparto por categoría o por cuenta y el detalle de cada categoría por sus notas. El período y la cuenta van en la dirección. |
| `/dashboard/accounts/:id?` | Cuentas | Tu total, las que suman y las que no, archivadas plegadas; la elegida al lado en escritorio y en su pantalla en lo demás. Hoja con la tarjeta en vivo y sus diseños, «Clasificar cuentas» (`?create=1` abre la de alta). |
| `/dashboard/categories/:id?` | Categorías | Lo que lleva cada una este mes, buscador, archivadas; la elegida al lado o en su pantalla. Hoja que propone icono y color por el nombre y avisa de las repetidas, «Organizar categorías». |
| `/dashboard/spaces` | Espacios | Una fila (o ficha) por espacio: tocarla lo usa, el lápiz lo edita. Hoja con nombre, moneda, color e icono (`?create=1` abre la de uno nuevo). |
| `/dashboard/backups` | Respaldos | Cuándo fue el último guardado desde este navegador (ámbar pasados 30 días), guardar otro y exportar los movimientos a CSV. |
| `/dashboard/backups/import` | Traer un respaldo | Elegir o soltar el archivo, que se analiza solo; qué trae, y «Crear espacio». `/dashboard/imports` y `/dashboard/backups/export` redirigen. |
| `/dashboard/settings` | Configuración | Mi perfil, Seguridad (contraseña, cerrar en los demás, qué se oculta) y Apariencia (`#apariencia`). Nombre y moneda del espacio se cambian en Espacios. |
| `/oauth/consent` | Permiso a otra app | Qué podrá ver, adónde vuelve y Autorizar o Rechazar. Usa el marco del acceso (`AuthCard`). |

`layouts/WorkspaceLayout.vue` carga la identidad, recuerda el espacio (`pisto.workspace`) y reúne:
lateral plegable, en una tarjeta que flota junto al contenido, agrupado en **Diario** (Billetera,
Movimientos, Estadísticas y Por confirmar, con cuántos hay) y **Gestionar** (Cuentas, Categorías, Espacios, Respaldos) con
Configuración y plegar al pie; menú de cuenta (nombre, correo, modo, tema y temporada, cerrar
sesión, que pregunta antes); paleta de comandos `Ctrl/Cmd + K`; en móvil, la misma isla flotante que la app (`BottomBar`:
Billetera, Movimientos, Registrar en el centro, Estadísticas y Más; se encoge al bajar por una
lista); y el panel de registro de movimientos. Los dibujos de las secciones son los de la app
(`NavGlyph.vue`): en línea, y rellenos en la que se ve. El selector de espacio se ve
siempre, con el color y el icono de cada uno (`SpaceMark`). Mientras contesta el servidor se ve el logo y una
barra que va y viene; a los 5 s dice «Pisto se está despertando», como la app. El cambio de espacio desmonta el módulo para cancelar peticiones anteriores y
no conservar datos del otro espacio. La cabecera pública (logo, tema, «Ingresar») solo se ve en la
landing y en el acceso (`App.vue`).

Cada módulo vive en `src/modules/finance/<nombre>` con carga diferida; el resumen está en
`src/views/DashboardView.vue`. Los módulos obtienen el espacio con `useWorkspace()` y el perfil con
`useProfile()`; el backend sigue siendo la autoridad para permisos y aislamiento.

Para añadir un módulo: crear su carpeta y vista, registrar una ruta hija y añadir su entrada a
`layouts/navigation.ts` (alimenta el lateral, «Más» y la paleta). Los componentes de una sola
pantalla pueden vivir junto a ella; los compartidos, en `src/components` y `src/lib`.

## Reglas compartidas con la app

Funcionan con las mismas reglas que la app móvil. La lógica está en `lib`, sin Vue, con sus pruebas en
`__tests__/rules.spec.ts`; si una regla cambia en la app, cambia también aquí:

| Archivo | Regla | En la app |
| --- | --- | --- |
| `wallet.ts` | Qué cuenta va delante, cuáles asoman y con cuál se paga una tarjeta | `home_wallet.dart` |
| `categoryGuess.ts`, `categorySuggestions.ts` | Categoría que parece por la nota; una prueba compara las palabras con las de la app | `category_guess.dart`, `category_suggestions.dart` |
| `merchants.ts` | Comercio que nombra una nota (o una categoría sin icono), para dibujar su logo; las dos leen `design/merchants` y sus casos | `merchant.dart` |
| `noteSuggestions.ts` | Notas ya usadas en una categoría | `note_suggestions.dart` |
| `batchParser.ts` | Lo que se entiende en «Anotar varios» | `batch_parser.dart` |
| `dateRanges.ts` | Rangos rápidos y cómo se nombran | `movement_filters.dart` |
| `statsPeriods.ts` | Períodos, con qué se comparan y sus barras | `statistics_period.dart` |
| `accountRules.ts` | Qué suma a tu total y qué tipo parece una cuenta por su nombre | `accounts_screen.dart`, `account_style.dart` |
| `categoryRules.ts` | Lo del mes por categoría, nombres repetidos, iconos a la vista | `category_month.dart`, `category_form.dart`, `icon_choices.dart` |

- **Billetera**: el mazo se recorre deslizando, con las flechas o tocando una de atrás, y se abre para ver
  todas. La de delante se recuerda por espacio (`pisto.frontAccount.<espacio>`).
- **Movimientos**: los filtros viven en la dirección (volver atrás y recargar los conservan); el texto
  buscado, no. Los ajustes de saldo de un mismo día se juntan en una fila.
- **Registrar** (`MovementSheet`): el botón de guardar dice qué falta. Pisto propone la cuenta (la última o
  la que se suele usar con esa categoría) y la categoría (por la nota), sin pisar lo que la persona eligió;
  el destino de una transferencia no se propone, salvo que solo haya uno. La hoja se abre desde el store
  `ui`: `openMovementSheet(m?)` crea o corrige, `repeatMovement(m)` copia otro con la fecha de hoy y
  `startMovement({ kind, accountId, destinationId })` empieza desde un atajo.
- **Anotar varios** (`BatchSheet`, se descarga al abrirla): cada línea se guarda por separado con su propio
  `operationId`. Si algo falla, lo guardado se queda y solo se reintenta lo que falta.
- **Por confirmar** (`modules/finance/inbox`, reglas en `lib/pendingDraft.ts`): cada aviso trae su borrador,
  con la cuenta que el servidor recuerda para esa tarjeta y la categoría que sugiere la nota. Elegir la cuenta
  una vez la pone en los demás avisos de la misma tarjeta. «Confirmar N listos» deja fuera los incompletos y
  los que se parecen a algo ya anotado. Confirmar dos veces lo mismo no duplica; descartar se deshace desde
  el mensaje. El script de Gmail que copia `NoticeKeys` es `tools/gmail-avisos/avisos-pisto.gs`, el mismo archivo.

- **Cuentas y Categorías** comparten el armazón: `SplitPage` (lista y detalle, con el id en la dirección, el foco
  y el desplazamiento al volver), `FoldList` (archivadas), `HintBanner` (sugerencias) y `useApply` + `ApplyFoot`
  (guardar varias cosas revisadas, una por una). Los datos y las acciones están en `useAccounts` y `useCategories`.
  Si al crear no llega respuesta, la hoja solo deja repetir el mismo intento, con su `operationId`.
- **Saldos ocultos**: el ojo tapa totales, saldos y los movimientos que se ven junto a ellos (Billetera y los
  detalles). La lista de Movimientos conserva sus importes, como en la app, salvo que se active «Ocultar el
  importe de cada movimiento» en Configuración: son dos preferencias (`useHideBalances`).
- **Hojas cortas** (`FormSheet`: perfil, contraseña, espacio): error y botones al pie, y no se cierran con algo
  escrito sin preguntar. Las filas que abren algo son `ActionRow`; las que se despliegan, `RowFold`; las dos van
  dentro de `.row-card`.
- **Espacios** (`lib/spaceStyle.ts`): el color y el icono son de este navegador; sin elegirlos salen del orden y
  del nombre, con las reglas de la app. Compartirlos entre equipos pediría guardarlos en la API.
- **Traer un respaldo** (`lib/imports.ts`): el servidor guarda dos revisiones por persona durante 15 minutos, así
  que volver al mismo archivo usa la que ya se tiene. Si caduca, se renueva sola al crear. Si no llega respuesta,
  se repite el mismo intento, que no duplica. No se puede salir mientras se crea.

## Estado compartido (Pinia)

- `ui`: lateral plegado (`pisto.sidebar`), paleta, hoja «Más», hoja de movimiento y dos contadores:
  `dataVersion` (algo cambió: las pantallas se refrescan **en segundo plano**, y si falla se conserva
  lo que se ve) y `profileVersion` (cambió el nombre visible: el layout relee el perfil sin pantalla
  de carga). Es el equivalente de `onDataChanged` en la app móvil.
- `inbox`: los avisos por confirmar del espacio, para el número del menú, la franja de Billetera y la pantalla.
  El layout lo carga y lo refresca cuando algo cambia o al volver a la pestaña tras un minuto.
- `toasts`: avisos en una región `aria-live`; los errores no desaparecen solos; los que llevan acción
  («Deshacer») duran 7 s.
- `confirm`: `useConfirm()` devuelve una promesa; sustituye a `window.confirm` con un diálogo propio
  (`components/ui/ConfirmDialog.vue`). Acciones destructivas: tono `danger`.
- `theme`: modo, tema y temporada (ver «Estilos y tema de Pisto»). `auth` (sesión de Supabase; `sendPasswordReset`, `updatePassword`, `changePassword`, que comprueba la actual, y `signOutOthers`).
  `lib/supabase.ts` usa solo `@supabase/auth-js`, con las opciones y la clave de almacenamiento de `createClient`:
  los datos van por la API, y el cliente completo pesaba 32 KB más.

Preferencias del navegador (no financieras, con `try/catch` por si el almacenamiento no existe):
`money-manager.theme`, `money-manager.palette`, `money-manager.season`, `pisto.sidebar`, `pisto.workspace`, `pisto.hideBalances`,
`pisto.hideAmounts`, `pisto.spaceStyles`, `pisto.lastBackup.<espacio>`,
`pisto.lastAccount.<espacio>`, `pisto.frontAccount.<espacio>`, `pisto.otherAccounts.<espacio>` y
`pisto.plainCategories.<espacio>` (lo que se dejó como estaba a propósito: no se vuelve a proponer).

## Dinero y fechas

Los importes viajan y se calculan siempre como `bigint` en unidades menores; **nunca `number`**. Solo
se formatean para mostrar (`lib/money.ts`: `formatAmount` → «L 1,250.00», «−$12.00», cada moneda por
separado). El conteo animado de cifras (`composables/useCountUp.ts`) muestra fracciones exactas y
termina en el valor exacto. Los gráficos usan razones calculadas con enteros (`lib/chartMath.ts`).
Guardar un movimiento o una cuenta usa un `operationId` fijado al abrir el formulario, de modo que
reintentar tras una respuesta dudosa no duplica nada.

## Gráficas

Hechas a mano con SVG y CSS (`components/statistics` y, para la Billetera, `components/charts`): barras de
períodos, línea de ritmo contra el período anterior, barras de reparto y línea de tendencia. **Desviación del plan:** el plan hablaba de
ECharts; con estas pocas formas no compensa su peso, y las propias gráficas dan lo que se pedía
(consultar un valor con puntero o flechas, vista de tabla, sin depender solo del color, animación
que respeta «reducir movimiento»). Si algún día se necesitan más tipos, se valorará Unovis o ECharts
importados por módulos.

## Landing

El teléfono de la portada (`HeroPhone`) enseña la app móvil de verdad: ocho capturas en WebP (cuatro
momentos, en claro y en oscuro; `public/phone`) que toma `node tools/landing-phone.mjs`. El script
corre `apps/mobile/tool/landing/landing_captures_test.dart`, que monta la app con datos inventados, anota un
café y la fotografía. **Hay que volver a correrlo cuando cambien la Billetera o Registrar en la app**; el mes que
se lee es el del día en que se tomaron. En la página, el marco, la hora y los iconos de estado son CSS y SVG, y no
cambian con el tema: es un aparato. Al verse toca Registrar, sube la hoja, elige Café, guarda y la Billetera ya lo
cuenta; pasa una vez. Sin movimiento solo se baja la última imagen (≈ 60 KB; las cuatro de un modo, ≈ 200 KB, y no
cuentan para el presupuesto, que mide JS y CSS).

Las demás muestras son los componentes de la propia web con datos inventados que cuadran entre sí y con el
teléfono (`components/landing/sample.ts`): si una pantalla cambia, su muestra cambia con ella. Son
`MovementsShot`, `NoticesShot`, `AccountsShot` y `StatsShot`, dentro de `SampleFrame`, que las deja quietas hasta
que se ven (`composables/useSeen.ts`), y `CategoryStrip`. Solo se copian a mano los filtros: los de verdad
arrastrarían los menús. Todo es decorativo (`aria-hidden` + `inert`): el texto de la página cuenta lo mismo y nada
de ello entra en el orden de tabulación. Los números de iconos y colores salen de sus catálogos; lo demás que se
afirma tiene que existir en la web.

Cada sección ocupa todo el ancho y se alternan dos fondos sin color, arena (`is-sand`) y blanco, con un corte
recto, sin esquinas ni sombra; el cierre va en tinta. El color lo ponen las muestras (tarjetas de cuenta e iconos
de categoría): con fondos verdes, azules o ámbar competían. Sobre el blanco, las tarjetas de las muestras son de
papel; sobre la arena, blancas. Nada sale a medias: los filtros que no caben enteros no se ven.

La moneda mordida va pegada a la pregunta del título. Los textos cuentan lo que hace la app con las palabras de
quien la usa («el vuelto», «se te juntaron»), sin lemas ni adjetivos, y cada dato se comprueba en el código.
`BiteCoin` es la ilustración de marca: la moneda con una mordida, como la «o» del logotipo, dibujada con
los colores del tema (en la banda de cierre se invierte). El rótulo «a mano» usa Caveat 600 reducida
al latín español (≈16 KB, `assets/fonts/caveat-600-subset.woff2`, licencia OFL en `CAVEAT-OFL.txt`); es
la única fuente aparte de Gabarito y solo se descarga en la landing. Para regenerar capturas de la
landing: `node tools/ux-audit/web/landing.mjs <etiqueta>`.

## Piezas reutilizables

`components/ui`: `SideSheet` (panel lateral en escritorio y hoja inferior en móvil), `RowMenu` (el
«⋯» de una fila), `SearchSelect` (combobox con búsqueda sin tildes ni mayúsculas, para zona horaria
y moneda), `SegmentedControl`, `EmptyState`, `BalanceFigure`, `HideBalancesButton`,
`ConfirmDialog`, `ToastRegion`, `SplitPage`, `FoldList`, `HintBanner`, `ApplyFoot`, `IconPicker`, `ColorSwatches`.
`components`: `MovementRow`, `MovementDetail` (el recibo), `MovementSheet`, `AccountSheet`,
`CategorySheet`, `CategoryDot`, `AccountDot`, `AccountMark`, `PasswordInput`. `components/wallet`: las tarjetas de
cuenta. `components/movements`: filtros, totales, tarjeta de un día y las partes de Registrar
(`AmountField`, `AccountCards`, `CategoryTiles`, `DatePill`, `NotePill`, `BatchSheet`). `components/inbox`:
fila, revisión, franja y llaves de los avisos del banco. `components/statistics`, `components/accounts` y
`components/categories`: las partes de esas pantallas.

Catálogos de datos: `lib/categoryIcons.ts` (77 iconos, **los mismos** que la lista permitida por la
API y que la app móvil; una prueba lo vigila), `lib/categoryPalette.ts` (17 colores con nombre, los
de la app móvil; también vigilado), `lib/accountStyle.ts` (icono y color por tipo de cuenta),
`lib/pickerOptions.ts` (zonas horarias y monedas con `Intl`, solo al abrir el selector).

## Estilos y tema de Pisto

Los tokens de color, tipografía, radios y movimiento salen de `design/tokens.json`; `npm run tokens`
genera `src/assets/tokens.generated.css`, que `theme.css` importa (`npm run tokens:check` lo vigila y
valida los contrastes). **No ejecutar Prettier sobre el archivo generado** (está en
`apps/web/.prettierignore`). La tipografía es Gabarito (`@fontsource-variable/gabarito`, OFL), la misma
que la app. El logotipo es `PistoLogo.vue` (`currentColor`; trazos generados por `npm run brand`); con
`seasonal` viste la p con el accesorio de la temporada, que se descarga solo si hay una puesta
(`brandSeasons.generated.ts`) y necesita 32 px de alto.

`MarvsSignature.vue` es la firma de quien hizo la app («Desarrollado por» y *marvs*). Al pie de
Configuración va completa, con Bony (`full`, 200 px); al pie de la pantalla de carga, solo el nombre y pequeño (80 px);
en ningún otro sitio. Usa los archivos originales (`public/marvs`, que copia `npm run brand`) como imagen, sin
recolorear; las reglas de su manual y los anchos están en `design/brand/marvs`.

Las secciones y las listas son **tarjetas**: `surface` sobre el papel, sin contorno y con radio 20
(`.card`, `.movement-list`, `.account-list`, `.day-group`). Una lista es una sola tarjeta con una línea
fina entre filas; un día de movimientos lleva dentro su cabecera. No anidar tarjetas.

`assets/main.css` solo importa, en orden: `theme`, `base` (reinicio, formularios, botones `btn`,
foco, `prefers-reduced-motion`), `layout` (estructura, hojas, diálogos, avisos), `components`
(campos, chips, filas, estados vacíos), `charts`, `statistics`, `manage` (cuentas, categorías, importar,
configuración), `wallet`, `movements`, `entry` (Registrar), `inbox` (Por confirmar; ahí vive el ámbar de «espera algo de ti») y `public` (landing y acceso). Usar tokens semánticos (`--color-surface`,
`--color-text`, `--color-muted`, `--color-border`, `--color-primary`, `--color-action-text`,
`--color-danger`, `--color-income`, `--color-negative`…); no introducir colores fijos. Los colores de
las categorías son datos del usuario, no del tema.

`src/stores/theme.ts` guarda tres cosas en este navegador y las pone como atributos en `<html>`:

- **Modo** (`data-theme`): Sistema, Claro u Oscuro.
- **Tema** (`data-palette`): Papel (sin atributo), Grafito o Bosque.
- **Temporada** (`data-season`): una capa sobre el tema que solo cambia el color de acción. En
  «Automática» la decide la fecha (`lib/seasons.ts`, la misma cuenta que la app) y se revisa al volver a
  la pestaña; también puede quedar una fija o ninguna.

`index.html` aplica modo y tema antes del primer pintado, y `main.ts` la temporada antes de montar.
Todo se elige en Configuración → Apariencia (`AppearanceCard.vue`; nombres, fechas y colores de las
vistas previas en `themes.generated.ts`). El modo también está en el menú de cuenta, la paleta de
comandos y la cabecera pública (`ThemeControl`).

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
primera pantalla) y **total ≤ 305 KB** (eran 300 hasta los logos de comercios). Medido el 2026-12-30: inicial ≈ 145 KB,
total ≈ 302 KB en 65 archivos: queda poco margen. Los logos no cuentan: cada uno se baja aparte, si sale en pantalla. Una pantalla de dentro baja ≈ 171–174 KB en unos 23 archivos, contando la carga inicial; la landing,
144 KB. `vite.config.ts` junta los iconos y lo que usan cuatro pantallas o más: sin eso eran 104 archivos y el
total no cabía. También quita al compilar las claves internas de los iconos (`plainIcons`, casi 3 KB). Si se toca esa regla, medir también lo que baja cada pantalla, no solo el total. Si se supera el
presupuesto, el script indica qué ajustar (¿una librería nueva, un icono de más?).

## Pruebas

`vitest` + `@vue/test-utils` + jsdom (`npm run test --workspace @money-manager/web`). Cada pantalla
tiene su prueba (`Dashboard`, `Transactions`, `Pending`, `StatisticsView`, `Accounts`, `Categories`, `Imports`,
`Backups`, `Workspaces`, `Settings`, `Login`, `ResetPassword`, `Home`, `Layout`) además de las de librería (`money`,
`format`, `statistics`, `movementView`, `pickerOptions`, `categoryIcons`, `categoryPalette`…).
Para las capturas de revisión (no se versionan): `node tools/ux-audit/web/capture.mjs <etiqueta>`
(ver `tools/ux-audit/README.md`).

## Estadísticas y configuración

Estadísticas agrega en backend y no mezcla monedas; Configuración persiste el perfil, y Espacios el nombre y la
moneda, mediante endpoints protegidos. Contratos y límites: `docs/statistics-settings.md`.

## Recuperación de contraseña

`/login?modo=recuperar` envía el enlace con `resetPasswordForEmail` (la respuesta es la misma exista
o no el correo). El correo lleva a `/restablecer`, donde Supabase deja una sesión temporal;
`updateUser({ password })` guarda la nueva y entra al espacio. **Requisito de configuración:** añadir
`<origen de la web>/restablecer` a las *Redirect URLs* de Supabase Auth (además de `pisto://auth-callback`
para la app móvil).
