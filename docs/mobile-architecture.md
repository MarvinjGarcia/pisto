# Flutter: base funcional y catálogos

## Módulos y límites

- `lib/main.dart`: configuración e inicialización. No concentra las pantallas.
- `lib/app.dart`: tema y puerta de sesión.
- `lib/core/auth`: SDK Supabase, renovación del token y persistencia de sesión
  mediante flutter_secure_storage. El cierre de sesión usa scope local, sin
  cerrar las sesiones de la web.
- `lib/core/api`: HTTP con bearer token, tiempo máximo y errores sin detalles
  privados. Las finanzas se leen exclusivamente mediante la API NestJS.
- `lib/core/theme`: tema de Pisto Claro/Oscuro/Sistema (preferencia local). `pisto_theme.dart` arma
  el `ColorScheme` explícito y los temas de componentes desde `tokens.g.dart`, generado de
  `design/tokens.json`; `PistoColors` expone los colores con significado (ingreso, gasto, saldo
  negativo, texto de acción). El amarillo es solo color de acción: los controles que Material pinta
  con `primary` (foco, progreso) van en tinta y los textos de acción usan `actionText`.
- `lib/core/brand`: el logotipo y el isotipo como vector (`PistoLogo`), a partir de
  `design/brand/v2/masters` mediante `npm run brand` (que también copia los iconos de Android y los
  favicons de la web del mismo kit). La tipografía es Figtree (OFL), incluida en
  `assets/fonts`; nunca se descarga en ejecución.
- `lib/core/format.dart`: formatos de fecha en español (`intl`); ninguna pantalla muestra fechas ISO.
  La app fija la localización en español (`es`) y usa los delegados de Material, de modo que
  selectores de fecha, tooltips y botones del sistema salen en español.
- `lib/features/auth`: ingreso con correo/contraseña y botón de ojo.
- `lib/features/workspaces`: modelos, repositorio y contenedor principal (`WorkspaceShell`). Barra
  inferior flotante (`core/widgets/pisto_nav_bar.dart`) con Billetera, Movimientos, «+» (Registrar),
  Estadísticas y Más. «Más» (`more_screen.dart`) abre sus módulos a
  pantalla completa, **agrupados** bajo un título discreto (frase corta, nunca etiquetas en
  mayúsculas): «Tu dinero» (Cuentas, Categorías), «Espacios y respaldos» (Espacios, Exportar e
  Importar respaldo; solo si están conectados) y «La app» (Configuración, Acerca de Pisto). Cada
  `MoreEntry` lleva su `group`; se agrupan las entradas **consecutivas** (quien arma la lista
  ordena) y la línea fina solo separa filas del mismo grupo. Un grupo sin entradas no pinta título.
  La hoja de cuenta (avatar) ofrece espacio (si hay varios), tema y cerrar
  sesión. Atrás vuelve a Inicio desde cualquier pestaña. «+» abre el alta rápida a pantalla completa
  (`features/movements/quick_add_sheet.dart`). **El importe es un campo de texto que usa el teclado
  numérico del dispositivo** (`TextInputType.numberWithOptions(decimal: true)`, `autofocus` al
  crear), no un teclado dibujado por la app: así no se apilan dos teclados al buscar una categoría o
  escribir una nota, y funcionan el pegado, la voz y el teclado que la persona ya usa. El filtro
  `core/amount_input.dart` admite `.` y `,` como decimal (se guarda con punto), máximo 9 cifras y 2
  decimales, y **rechaza en lugar de recortar** (un importe nunca cambia en silencio; lo ambiguo
  pegado, como «12.345», se rechaza). Los botones «Continuar» y «Guardar» quedan fijos sobre el teclado y lo
  rellenable se desplaza; elegir categoría, fecha o cuenta esconde el teclado, y «Guardar y añadir
  otro» lo devuelve al importe. La última cuenta usada por espacio se recuerda con
  `core/usage_store.dart` (`SharedPreferencesAsync`, solo un identificador, nunca importes).
  **Creación por pasos**: tipo, cuenta e importe → categoría o destino → revisión, fecha y nota.
  `movement_flow.dart` contiene el marco visual y el resumen; `quick_add_sheet.dart` conserva el
  borrador, las validaciones y el intento de guardado. Atrás retrocede un paso sin perder datos.
  El primer paso va directo al contenido, sin título ni explicación: el tipo son tres píldoras
  (`movement_type_selector.dart`, la elegida en tinta; con letra grande pasan a la línea de abajo),
  el importe es la cifra protagonista (64 px, sin subrayado, y se encoge a 52 y 40 solo cuando es
  larga para no desplazarse dentro del campo) y la cuenta es una píldora con icono y nombre («Desde …»
  en una transferencia). El nombre del espacio va discreto bajo el título; el número de paso lo dicen
  las barras y, como etiqueta de accesibilidad, «Paso N de 3» (ya no se escribe como texto).
  `movement_category_picker.dart` muestra casillas con iconos de 56 px (solo la elegida lleva marco),
  hasta seis categorías usadas recientemente y el resto en grupos desplegables del catálogo de
  iconos, cada uno una fila plana con una línea fina. Los grupos siguen plegados a propósito: hay
  usuarios con decenas de categorías y una rejilla abierta sería interminable. La búsqueda
  ignora tildes y encuentra categorías en grupos cerrados. Las categorías sin icono pueden usar
  la sugerencia local existente para presentarse; esto no modifica los datos guardados. La edición
  mantiene el formulario completo y los reintentos mantienen exactamente el mismo payload.
  **Notas sugeridas** (`note_suggestions.dart`): junto al botón de la nota, bajo el importe, se ofrecen
  las notas que ya se escribieron en esa categoría (en transferencias, las de otras transferencias) y se
  ponen de un toque; al escribir la nota, o al corregir, salen encima como «Anotado antes». Es lo más cercano a una subcategoría sin cambiar el modelo: «Streaming» →
  «Netflix», «Spotify»… porque así se anotaron. **Fuente**: el servidor, sobre todo el historial
  (`GET /workspaces/:id/transactions/note-suggestions?kind=&categoryId=`, solo lectura, sin
  migración; `ApiMovementRepository.noteSuggestions`). La hoja pregunta una vez por tipo y
  categoría en cuanto se elige la categoría (o la cuenta de destino, en una transferencia), y lo guarda; tras «Y otro» olvida esa respuesta para volver a
  preguntar con lo recién anotado. **Respaldo**: mientras llega la respuesta, o si no llega (sin
  conexión, API antigua que responde 404), se calculan en el móvil con los últimos 100 movimientos que
  la hoja ya descarga para ordenar las categorías, así que siempre hay algo que ofrecer y al instante;
  una respuesta del servidor, aunque venga vacía, manda sobre la local. Las dos fuentes aplican las
  mismas reglas (`note_suggestions.dart` y `TransactionsService.noteSuggestions`, constante
  `MAX_SUGGESTED_NOTE_LENGTH`): solo notas de hasta 24 caracteres (una frase no se repite), sin
  anulados, «netflix» y «Netflix » cuentan como una (grafía más reciente), orden por veces usada y
  luego recencia, máximo 6, una sola línea desplazable. Un toque rellena la nota (se puede editar), otro sobre la misma la
  quita, y otra sugerencia la reemplaza. A medio escribir la fila se estrecha como un autocompletado
  y desaparece si lo escrito no coincide con ninguna, así una nota propia nunca se pisa. Va ENCIMA de
  la nota y no debajo: con el campo abierto o el teclado levantado, lo de abajo queda tapado por los
  botones fijos. Solo en la creación; la hoja de corrección no la lleva. **Despliegue**: no hay
  migración. Conviene desplegar la API antes que la app, aunque no es obligatorio: contra una API
  antigua la app sigue ofreciendo las sugerencias de los últimos 100 movimientos.
  **Pestañas vivas**: cada pestaña se construye la primera vez que se abre y después se mantiene
  (`Offstage` + `TickerMode`: oculta no se pinta ni anima), así que conserva posición, filtros y
  periodo al volver. Los datos se actualizan **en segundo plano** (sin vaciar la pantalla y
  conservando lo que había si falla) cuando: se toca la pestaña activa; algo pudo cambiar los datos
  (se cerró el alta o un módulo de «Más»: la pestaña visible al momento, las demás al
  mostrarse); o pasaron 5 minutos desde su última carga. Cada pantalla recibe un `Listenable refresh`.
  Elegir Movimientos a mano descarta el filtro con que se llegó desde una gráfica; cambiar de espacio
  descarta todas las pestañas ya vistas.
  **Acceso directo del icono** «Registrar gasto» (`core/shortcuts/app_shortcuts.dart`, plugin
  `quick_actions`): solo se ofrece a quien puede registrar; si la app se abre desde él, el flujo de
  alta se abre en cuanto cargan los espacios. El icono (`ic_shortcut_add`) está protegido del reductor
  de recursos en `res/raw/keep.xml`.
  **Mosaico de Ajustes rápidos y widget** «Registrar gasto» (solo Android, nativos en Kotlin bajo
  `android/app/src/main/kotlin/…/money_manager/`): `QuickAddTileService` (el mosaico, como la linterna)
  y `QuickAddWidgetProvider` (botón amarillo en la pantalla de inicio). Los dos lanzan el intent que
  arma `QuickAddLauncher`, **idéntico al del acceso directo del icono** (acción `RUN` + extra
  `"some unique action key" = "add_expense"`, el contrato de `quick_actions_android`), así que no hay
  Dart nuevo para recibirlo: llega por `AppShortcuts.listen` con la app cerrada o abierta y el shell
  abre el alta cuando cargan los espacios. No llevan datos (el widget no muestra saldos ni importes y
  nunca se actualiza solo) y el candado biométrico pasa primero. A diferencia del acceso del icono,
  que se oculta a los lectores, el mosaico y el widget siempre están a la vista: si el espacio es de
  solo lectura el shell avisa con un mensaje en lugar de no hacer nada. Si cambia el plugin, los
  nombres del extra y del tipo viven en `QuickAddLauncher` (las dos constantes).
  *Cómo agregarlos:* mosaico → bajar el panel de Ajustes rápidos, lápiz «Editar» y arrastrar
  «Registrar gasto»; en Android 14 con la pantalla bloqueada pide desbloquear antes. Widget → mantener
  pulsado un hueco de la pantalla de inicio › Widgets › Pisto › «Registrar gasto». *Cómo probarlos en
  el emulador* (`flutter run`; la sesión real del AVD no se toca). **Estado:** compila y las pruebas
  de Dart del camino de recepción pasan, pero el mosaico y el widget **aún no se han visto en un
  dispositivo**: probarlos así la primera vez: `adb shell cmd statusbar
  add-tile com.marvinjgarcia.money_manager/.QuickAddTileService` agrega el mosaico y
  `adb shell am start -a android.intent.action.RUN -n
  com.marvinjgarcia.money_manager/.MainActivity --es "some unique action key" add_expense`
  reproduce lo que envían ambos.
- `lib/features/movements`: lista agrupada por día con **búsqueda** (nota, categoría o cuenta; espera
  350 ms tras teclear), filtros y detalle en hoja. **Deslizar** una fila a la izquierda la anula sin
  pedir confirmación y ofrece «Deshacer» (`POST …/restore`); desde el detalle, «Anular» sí pide
  confirmación y un movimiento anulado ofrece «Restaurar». **Corregir** abre la misma hoja de alta
  (`quick_add_sheet.dart`) en modo corrección: el tipo no cambia, todo viene relleno, conserva la hora
  original y se guarda con PATCH sin identificador de operación; si la cuenta del movimiento ya está
  archivada hay que elegir otra. Cada cambio avisa a `WorkspaceShell` (`onDataChanged`) para que las
  demás pestañas se actualicen al mostrarse. El formulario clásico en diálogo se eliminó.
  Arriba, las cuentas son una pila de tarjetas (`AccountWalletSelector`): deslizarla cambia de
  cuenta y la lista se filtra; «Cambiar cuenta» abre el buscador. Para que se descubra, las
  primeras veces la tarjeta de delante se **empuja a la izquierda** (34 px, 2° de giro) y deja
  asomar la siguiente: a los 0,9 s de abrir, ~1,2 s, una sola vez por pantalla. Se cuenta en
  `UsageStore.walletHints` (por dispositivo, tope 3) y se corta para siempre al cambiar de
  cuenta; se detiene al tocar o deslizar, no sale con «Quitar animaciones» ni si las
  preferencias no se pueden leer. `MovementsScreen.usage` es opcional: sin él no hay pista.
- `lib/features/about`: «Acerca de Pisto» (logotipo, lema, versión instalada con `package_info_plus`).
- `lib/features/home`: Inicio (saldo, billetera de cuentas y últimos movimientos).
- `lib/features/accounts`: alta, consulta, edición, archivado/restauración y formulario;
  `account_style.dart` (icono y color por tipo, sugerencia de tipo por nombre) y el asistente
  `account_classifier.dart`.
- `lib/features/categories`: catálogo ingreso/gasto con 69 iconos (`category_icons.dart`), paleta
  de 16 colores (`category_palette.dart`), sugerencias por nombre (`category_suggestions.dart`),
  formulario, selector de iconos y asistente `category_organizer.dart`.
- `lib/core/motion`: el movimiento de la app (ver «Movimiento» abajo).
- `lib/core/catalogs`: monedas (con nombre en español) y zonas horarias para los selectores.
- `lib/core/widgets`: `EmptyState` (ilustración de monedas), `PickerField` y
  `showSearchablePicker` (listas con buscador), `HintBanner`, `ApplyBar`, `TintedDot`.
- `lib/features/settings`: apariencia. Perfil/espacio completos se portarán después.

El cambio de espacio o usuario desmonta la vista anterior. No se guardan
movimientos ni saldos en el dispositivo ni se usa una clave administrativa.
Los importes se procesan con BigInt; archivar una cuenta no elimina su saldo.
La sesión persistida y el tema son locales a cada instalación. No es modo offline.

## Movimiento

Toda animación propia **respeta «reducir animaciones»** (en Android, «Quitar animaciones»): se
calcula con `motionDuration(context, …)` o se comprueba `reduceMotion(context)`
(`MediaQuery.disableAnimationsOf`), y sin movimiento queda el estado final. Duraciones y curva salen
de `design/tokens.json` (`PistoMotion`). Piezas en `lib/core/motion`:

| Pieza | Para qué |
| --- | --- |
| `StaggeredEntry` | Entrada escalonada (fundido + 14 px) de la primera carga de listas y secciones; el retraso va dentro de la curva, sin temporizadores. No se repite al actualizar ni al desplazar. |
| `CountUp` | La cifra grande de Inicio «cuenta» al aparecer o al cambiar de moneda. Solo visual: usa `BigInt` exacto (nunca `double`), termina en el valor exacto y el lector de pantalla oye siempre el valor final. No cuenta si los saldos están ocultos. |
| `ContentTransition` / `ContentResize` | Transiciones de 200 ms entre pasos, filtros y vistas del Home, y expansión de grupos y tabla. Mantienen una sola vista activa, preservan foco/estado y omiten movimiento cuando se solicita reducir animaciones. Al retroceder un paso se invierte el desplazamiento. La selección de categoría usa una escala suave de 180 ms. |
| `Skeleton` / `SkeletonPage` | Esqueletos con la forma de Inicio, Estadísticas y Movimientos; un solo anuncio accesible en vez de decenas de bloques. |
| `Haptics` | `saved` (media) al guardar, `cancelled` (fuerte) al anular, `selection`. Nunca falla. |
| `showCelebration` | Tarjeta breve con el isotipo al guardar el **primer movimiento** del espacio (las aperturas de saldo no cuentan; si no se pudo leer el historial no se asume que esté vacío). No bloquea toques; se va sola. |
| `PistoPageTransitionsBuilder` | Eje compartido horizontal para Cuentas, Categorías, Configuración… (paquete `animations`). |
| `TabFade` | Fundido corto al cambiar de pestaña. |

**Rendimiento**: no se puede medir en el emulador de escritorio (los tiempos de ráster no son los de
un teléfono). Para medirlo: `flutter run --profile` en un teléfono físico, abrir DevTools →
Performance, y mirar que al desplazar Movimientos y abrir la hoja de alta no haya cuadros de más de
16 ms de forma sostenida (`flutter run --profile --trace-skia` si hace falta). `StaggeredEntry` no crea
controlador si no va a animar, y todos se liberan en `dispose`.

**Familia de iconos**: la app usa **iconos Material** y la web **Lucide**; no se unifican. Los
identificadores de categoría son nombres de Lucide (así los entienden ambas) con un glifo Material
equivalente en la app. Pasar el móvil a Lucide añadiría una dependencia y un riesgo de desfase sin
mejorar nada que la persona perciba.

## Privacidad y botón «+»

**Ocultar importes.** `core/privacy.dart`: `PrivacyController` (dos preferencias de este dispositivo,
guardadas en `UsageStore`: `pisto.hideBalances` y `pisto.hideAmounts`) y `PrivacyScope`, un
`InheritedNotifier` que `MoneyManagerApp` coloca **por encima del navegador**, así que llega también
a las hojas y los diálogos. Una pantalla suelta sin ámbito (pruebas) no oculta nada y no ofrece
interruptores. Los importes se dibujan siempre con `privacy.total(...)`, `privacy.amount(...)` o
`privacy.summary(...)`, nunca con `formatAmount` directo, para que la preferencia no se salte.

| Preferencia | Qué oculta |
| --- | --- |
| **Ocultar saldos y totales** (el ojo de Inicio es el mismo interruptor) | Inicio entero (saldo, lo que queda del mes, cuentas, lo que entró y salió por la de delante, los importes de los últimos movimientos y lo que suma el aviso de «por confirmar»), saldo de cada cuenta en Cuentas (y «Saldo actual» al editar), cifras de Estadísticas (total, trío, lectura de la barra, tabla, desglose y el eje de la gráfica) y los totales de la búsqueda de Movimientos. |
| **Ocultar importes de movimientos** | El importe de cada movimiento (listas, detalle y revisiones), el neto de cada día y también los totales de la búsqueda (delatan lo mismo). |

La forma de las gráficas no se oculta (no dice cuánto es); sí su eje y sus textos. Configuración →
**Privacidad** (`features/settings/privacy_section.dart`) ofrece los dos interruptores; también
aparece en «Apariencia» cuando no hay repositorio de ajustes.

**Barra inferior.** Una isla que flota sobre el contenido (`core/widgets/pisto_nav_bar.dart`): 70 px de
alto, radio 30, a 12 de los lados y a 18 del borde (o 6 por encima de la barra de gestos), con un ancho
máximo de 460. Siempre las mismas opciones, con su nombre, y el «+» en el centro exacto: los dos lados
miden lo mismo y, dentro de cada uno, la opción de la orilla (nombre corto) pesa menos que la de dentro.
La sección que se ve va **rellena y con el color de la cuenta de delante** en la billetera; las demás, en
línea. No lleva fondo ni marca aparte, y se distingue también con una cuenta gris porque cambia la
forma, no solo el color. `navTone` oscurece (o aclara) el color de la cuenta hasta que se lee sobre la
barra; `HomeScreen.onFrontAccount` avisa cuál es.

- **Transparencia.** El fondo es la línea del papel (`outlineVariant`) al 70 %, con un difuminado de 9 px
  (`_barOpacity` y `_barBlur`): se intuye lo que pasa por detrás sin ensuciar los nombres. La sombra se
  pinta solo por fuera (`NavShadowPainter`), porque por debajo se vería a través; en oscuro no hay.
- **El contenido pasa por detrás.** `WorkspaceShell` usa `Scaffold.extendBody`, así que cada pestaña deja
  al final de su lista el aire de `navBarClearance(context)` en vez de una medida fija. Un velo del color
  del papel apaga lo que quedaría cortado bajo la isla, y a los lados y debajo de ella los toques no
  llegan a la fila de detrás.
- **Al bajar por la lista se encoge** al 94 % y vuelve al subir o al cambiar de pestaña
  (`WorkspaceShell._followScroll`). Con las animaciones reducidas no cambia de tamaño.
- **Nombres.** 11.5 px en un teléfono de 390; se achican todos por igual hasta 10.3 en uno angosto. La
  letra grande del sistema los agranda hasta un 20 %: la pulsación larga enseña el nombre completo.
- Cambiar de sección da una vibración de selección; tocar la que ya se ve solo la refresca, sin vibrar.

**Botón «+».** `NewMovementButton` es una opción más: una moneda del color de acción del tamaño de los
demás dibujos. Abre directamente el alta rápida en **Gasto**, y gira hasta ser una «×» mientras la hoja
está abierta. Si no se puede crear (lectores o módulo ausente), se omite y el ancho se reparte entre las
secciones. `pisto_nav_bar_test.dart` mide con la letra de la app que el «+» queda centrado y que los
nombres respiran en 320, 360, 390 y 430 px, y que todo se lee en los tres temas.

**La espera del servidor.** El servidor gratuito se duerme a los 15 minutos y tarda en contestar. Lo mide
`core/api/server_warmup.dart` y lo cuentan, con las mismas palabras (`WakingText`, en
`core/widgets/waking.dart`), tres sitios:

- **Inicio: una tarjeta arriba de todo** (`features/home/home_wait.dart`). La mascota duerme echada sobre la
  barra de avance; cuando el servidor contesta bosteza, llegan los datos, brinca y la tarjeta se pliega. Se
  sigue viendo lo último guardado. `HomeWait` decide la etapa (durmiendo, tardando de más, despertando,
  buscando, listo, sin conexión) juntando el servidor con lo que está cargando Inicio; la tarjeta solo entra
  y sale estando a la vista, para no mover lo que se lee más abajo. Sin conexión dice eso y ofrece
  «Reintentar»; si el servidor contestó con un error, dice «No pudimos actualizar».
- **En las demás secciones, o con Inicio ya bajado: una píldora sobre la barra** (`PistoNavBar.note`). Nunca
  las dos a la vez (`HomeWait.onScreen`).
- **La primera carga**, cuando aún no hay nada que enseñar: ver `mobile-startup.md`.

Lo que se toca mientras tanto **queda pedido**: la opción de la barra se enciende y late, y la tarjeta (o la
píldora) dice «Al despertar te llevo a Movimientos», con una × para dejarlo; tocar otra vez la misma opción
también lo suelta. Solo se recuerda lo último. «Jugar» abre los juegos y lo pedido espera a que se salga de
ellos. La barra de avance y los segundos salen de lo que tardaron los últimos arranques en frío: sin una
medida, un tramo va y viene y no se da una cifra. Sin internet se sigue intentando cada pocos segundos
mientras la app se vea, y al volver la conexión lo que faltaba se pide solo.

**La mascota acompaña lo que la app está haciendo**; no vive en ninguna pantalla. Sale en las esperas (la
tarjeta, la píldora, la primera carga), al recargar, en los estados vacíos, en los errores y en las
celebraciones. Su gesto se hace una vez y se queda quieta; solo en una espera (`PistoMascot(loop: true)`)
sigue respirando o husmeando. Junto al total de Inicio queda únicamente la escena de la temporada.

**Las temporadas** visten tres cosas: el color de acción en toda la app (`design/tokens.json`), la p del logo
en la cabecera de Inicio y una escena a la derecha del total (`core/brand/season_scene.dart`): pinos con luces
en Navidad, la bandera en septiembre y un atardecer de playa en Semana Santa. Reglas:

- **La escena se apoya en algo.** Sale de detrás de la tarjeta que sigue (el aviso de movimientos o la
  billetera), que por eso es opaca y le tapa siempre el borde de abajo. Sin billetera, o con el aviso de que
  faltó una gráfica en medio, no sale.
- **Manda la cifra.** Si el total es tan largo que la tocaría (`HomeBalance.reach`), no sale. La píldora del
  mes va por delante, y sus dos frases («Te quedan…», «Te pasaste…») son cortas para dejarle sitio.
- **Entra una vez**, al abrirse la cortina del arranque, y se queda quieta. Con «reducir animaciones» ya está
  puesta. Mientras la mascota se asoma al recargar, se atenúa.
- **La p se viste a 32 px** (28 sin temporada), el mínimo del kit para los accesorios. `PistoLogo(overhang:
  true)` mide solo las letras: el accesorio sobresale y la palabra no se corre del margen. El logotipo del
  arranque aterriza sobre esas letras.
- Lleva los colores y los dos tonos planos de los accesorios de la p. Una temporada nueva se dibuja ahí, y
  `season_scene_test.dart` comprueba que no asome por debajo ni se meta bajo la cifra; con
  `--dart-define=SEASON_CAPTURES=<carpeta>` guarda capturas para revisarla a ojo.

**Recargar** (`core/widgets/pisto_refresh.dart`). En Inicio la mascota se asoma por el borde derecho, junto al
total, según se jala; busca con su lupa mientras llegan los datos, guiña y se va (`RefreshPeek`). No dice
nada, no empuja el contenido y va detrás de la cifra. En las demás pantallas baja un círculo pequeño con su
cara. Quien eligió no tener mascota ve la «p» de la marca, y con «reducir animaciones» nada se mece.

**Reglas de estilo (pasada de noviembre de 2026).** Superficies: como mucho una tarjeta por
pantalla (el héroe, como el saldo); el resto va plano, separado por espacio o por líneas finas.
Radios: solo los de `PistoTokens` (`radiusSm` 8, `radiusMd` 12, `radiusLg` 16, `radiusXl` 22,
`radiusPill`), más `radiusXl + 2` para las superficies héroe (tarjeta de saldo). Quedan fuera la isla
de la barra inferior (30), las barras de 2–6 px, los `CircleAvatar`, la celebración, la carga de marca y los iconos en
cuadrado de radio proporcional (`CategoryDot`). Cifras: el tema activa cifras tabulares
(`FontFeature.tabularFigures`) en cuerpo, títulos y etiquetas, para que los importes de una lista
se alineen dígito a dígito; los titulares grandes quedan proporcionales. Cabecera: logo de 28 px
y avatar, con el nombre del espacio activo debajo del logo (candado si está protegido), también
cuando solo hay un espacio. En el perfil, «Cambiar espacio» abre la lista con el activo marcado,
los candados y las opciones de crear y gestionar espacios, antes del tema y de cerrar sesión.
Movimientos (`movements_screen.dart`): todo lo que acota la lista va en **una fila** que se desliza
(`MovementFilterBar`): la lupa y los filtros Tipo, Fecha, Cuenta, Categoría y Anulados. La lupa abre
debajo el campo de búsqueda, que solo ocupa sitio mientras se usa; cerrarla quita lo buscado. Un filtro
puesto se llena de tinta, dice su valor, pasa delante y lleva una «×» que lo quita. Debajo, los totales
(`MovementTotals`) como texto suelto, sin caja, alineados con el contenido de las tarjetas: con la lista
entera, lo que salió y entró en el mes (tocarlos filtra ese mes); con filtros, lo que suman, con
«Quitar filtros». Miden lo mismo en los dos casos para que la lista no se mueva. Antes eran cuatro
franjas con la misma forma (búsqueda, tipo, filtros y totales) que se llevaban media pantalla. La hoja de detalle lleva sus datos como filas planas con línea fina y un solo botón
con relleno (Corregir o Restaurar); «Repetir» va al lado en tono neutro, y Anular (en rojo) y Cambios
son botones de texto. Tocar ahí la categoría o la cuenta filtra la lista por ella.

Estadísticas: se quitó la línea «↑ 3.1 % más · vs. 12 ago – 10 sept», porque el porcentaje ya está
bajo cada cifra del selector; su frase completa vive en la ayuda de cada pestaña (`comparisons` de
`StatTrio`). La leyenda «Gastos · 30 días» se conserva (nombra también la cuenta filtrada). El
promedio es una línea de texto, sin caja. Cada categoría del ranking ocupa dos líneas (nombre e
importe; barra con «reparto · variación» al final, con ancho mínimo fijo para que todas las barras
terminen en el mismo punto y se comparen); con letra grande ese texto baja debajo de la barra.

**Campos de texto rellenos (globales, en `pisto_theme.dart`).** Un fondo tonal (`surfaceMuted`) de
esquinas redondeadas y sin contorno; la etiqueta flota dentro de la caja y solo el foco (tinta) y el
error (rojo) dibujan una línea en el borde inferior (`UnderlineInputBorder` con radio). Un campo que
solo lleva texto de ayuda (la búsqueda) pide su propio `contentPadding` para que el texto quede
centrado: el relleno por defecto reserva sitio para una etiqueta que ahí no existe. Los chips ya no
llevan palomita (`chipTheme.showCheckmark: false`): la selección es la píldora de tinta. El texto de
ayuda de `PickerField` admite hasta 3 líneas.

Más, Cuentas, Categorías y Configuración: Más es una lista de filas planas con línea fina y sin título
(la barra de abajo ya dice dónde estás). Cuentas y Categorías sustituyen la barra amarilla de ancho
completo por un «+» redondo (`IconButton.filled`, tooltip «Nueva cuenta» / «Nueva categoría») junto
al título; la nota sobre archivar vive en una «ⓘ» (`core/widgets/info_tip.dart`). Configuración
separa sus bloques (perfil, espacio, apariencia, seguridad, privacidad) con una línea fina, usa
títulos de sección discretos y sus botones «Guardar perfil» / «Guardar espacio» miden lo que su texto,
a la derecha. Seguridad y Privacidad dibujan su propia línea de arriba para no dejar una línea suelta
cuando no se muestran. Se mantienen los dos guardados independientes (perfil y espacio son llamadas
distintas a la API y se pueden reintentar por separado).

Pantallas secundarias (revisadas una a una): **Espacios** sigue el mismo patrón que Cuentas y
Categorías (título a la izquierda y «+» redondo con tooltip «Crear espacio»; cada espacio es una fila
plana con línea fina, sin tarjeta con borde; el activo lleva una píldora de tinta «Espacio activo» y
su icono en tinta; «Abrir espacio» y «Editar» son botones de texto, y con letra grande la píldora baja
debajo del nombre). El **selector de cuenta del alta** usa filas planas, sin flecha en cada una, y
marca la elegida con un fondo tonal y una palomita de tinta (antes, tarjetas con borde y verde). La
**selección en las listas** es en tinta sobre un fondo tonal en todo el tema
(`listTileTheme.selectedColor` / `selectedTileColor`), como chips y barra inferior; así la hoja
«Cambiar espacio» ya no marca el activo en amarillo. Se revisaron y **se dejaron como estaban**:
formularios de cuenta y de categoría, asistentes de clasificar y organizar, buscador de zona horaria y
moneda, hoja de perfil, exportar e importar respaldo, «Acerca de», los avisos «sin tipo / sin icono»
y las pantallas vacías de primer uso: ya encajaban con el estilo (una sola acción principal por
pantalla, selección en tinta, sin cajas dentro de cajas).

Aplicado a todas las pantallas de la app móvil; los radios, las cifras tabulares y los campos son
globales.

## CRUD de cuentas y categorías

La app utiliza los endpoints existentes POST/PATCH de la API y solicita las listas
con `status=all`. Los filtros Activas/Archivadas/Todas no alteran la información
histórica. Owner/admin/member pueden escribir; viewer y roles desconocidos no
tienen controles de escritura. La API y PostgreSQL siguen validando los permisos.

La moneda y saldo inicial de las cuentas solo se establecen al crearlas. Editar
envía nombre, tipo e inclusión en el total, nunca sobrescribe saldos. El saldo
inicial acepta signos, punto/coma decimal y hasta dos decimales, sin separadores
de miles; se convierte a unidades menores con BigInt y se verifica el límite.
Las categorías mantienen su tipo ingreso/gasto al editar. Sus iconos son identificadores de
lucide (los de la web) con un glifo Material equivalente en la app; la lista permitida vive en
`apps/api/src/categories/icon-catalog.ts` y un test móvil exige que ambas coincidan. Para
**añadir un icono**: agregarlo a esa lista de la API, a `categoryIconCatalog` (con etiqueta,
grupo, glifo y sinónimos) y, si la web debe dibujarlo, a `CategoryIcon.vue`; no hace falta migración.

Los asistentes «Organizar categorías» y «Clasificar cuentas» proponen según el nombre pero no
guardan nada hasta «Aplicar»; guardan una a una (idempotente, con el mismo PATCH que el formulario),
informan los fallos sin detalles internos y se pueden repetir. Las cuentas solo cambian de tipo.

**Restablecer contraseña**: el acceso envía el correo con `resetPasswordForEmail` y responde igual
exista o no la cuenta. El enlace vuelve a la app por `pisto://auth-callback` (filtro de intención en
el manifiesto de Android; configurable con `AUTH_REDIRECT_URL`) y debe estar en las URL de
redirección de Supabase. Al abrirlo, `SessionController.recovering` muestra la pantalla de
contraseña nueva antes de la app; cerrar sesión lo cancela. En iOS el esquema `pisto` está
declarado en `Info.plist`; falta comprobar el flujo completo en un dispositivo.

Archivar requiere confirmación; restaurar es directo. Los recursos archivados
no ofrecen edición hasta restaurarlos. No existe borrado destructivo.

Cada formulario genera un UUID v4 por alta. Si la respuesta es incierta, congela
el payload y reutiliza UUID/datos para reintentar. Al cerrar el formulario se
refresca la lista, incluso si se cancela después de un fallo, para comprobar si
el servidor llegó a guardar. Nunca se afirma rollback por un timeout de red.
Los errores 4xx definitivos, salvo conflicto 409, permiten corregir campos.
El cambio de sesión reconstruye el navegador y elimina también diálogos privados.
Un controlador de catálogo ignora lecturas tardías tras desmontarse y bloquea
escrituras simultáneas. Al volver al resumen se consultan los saldos actualizados.

## Ejecutar

Mantener encendido el backend habitual. Para abrir el emulador existente:

```powershell
flutter emulators --launch Pixel_6
cd C:\PROJECTS\MM\money-manager\apps\mobile
```

Abre `money-manager` o solo `apps/mobile` en VS Code, con las extensiones Dart y
Flutter instaladas. Selecciona Android en la barra de estado y **Money Manager ·
Flutter** en Ejecutar y depurar. Pulsa F5: se iniciará una sesión del depurador
con hot reload, hot restart, pausa y breakpoints, no un proceso de npm.

Las configuraciones `.vscode/launch.json` y `tasks.json` existen en ambas carpetas
y se versionan sin credenciales. La tarea previa ejecuta
`tools/prepare-mobile-config.mjs` y genera `apps/mobile/dart-defines.local.json`,
ignorado por Git; Flutter lo recibe mediante `--dart-define-from-file` en toolArgs.
El archivo se regenera cada vez que se inicia con el perfil de F5 indicado. No es necesario copiar claves
al launch.json. Node debe estar en PATH para esta pequeña tarea, pero no inicia la app.

La tarea reutiliza únicamente VITE_SUPABASE_URL y VITE_SUPABASE_PUBLISHABLE_KEY
de `apps/web/.env`; no lee `apps/api/.env` ni su conexión PostgreSQL. También
permite valores públicos propios en `apps/mobile/.env`, ignorado por Git.
Bloquea claves secretas y service_role. Las claves públicas se incluyen en la
compilación, por lo que jamás deben sustituirse por credenciales administrativas.

Por defecto la API es `http://10.0.2.2:3000/api/v1`, dirección del PC desde
el emulador Android estándar. Selecciona el dispositivo Android en la barra del editor.
Ya no se utiliza FLUTTER_DEVICE ni el package.json/lanzador npm móvil.

En un teléfono físico por USB:

```powershell
adb reverse tcp:3000 tcp:3000
```

Crear `apps/mobile/.env` con `API_BASE_URL=http://127.0.0.1:3000/api/v1` y dejar
las variables Supabase ausentes para reutilizar las públicas de la web. Alternativa:
usar la IP LAN del PC con autorización de red/firewall y ambos en la misma red.
Nunca desactivar la verificación TLS de Supabase. HTTP local se habilita solo
en el manifiesto Android de debug; una versión release necesitará API HTTPS.
Las copias automáticas Android de la app se deshabilitan para no restaurar sesiones
cifradas en un dispositivo distinto.

Ingresar con la cuenta existente y seleccionar **Respaldo personal** para ver
los datos importados. Deslizar hacia abajo refresca saldos/cuentas; el icono de
actualización del encabezado vuelve a consultar los espacios.

## Verificación y siguiente etapa

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

Las pruebas usan datos y sesiones sintéticos. El JSON público generado también
se incluye como asset: en debug, si el IDE omite los dart-defines, la app lo carga
al iniciar. Nunca se empaqueta el `.env` completo. Hay que generar el JSON antes
de la primera compilación; los cambios del `.env` requieren volver a ejecutar
la tarea y reiniciar la app. Release sigue requiriendo dart-defines explícitos.
Alternativa por CLI:

```powershell
# Desde la raíz del repositorio:
node tools/prepare-mobile-config.mjs
cd apps/mobile
flutter run --dart-define-from-file=dart-defines.local.json
```

Cambiar la configuración de compilación requiere detener e iniciar la sesión;
un hot reload no sustituye los dart-defines.
La sesión real, persistencia nativa y lectura de la API se deben comprobar en
emulador/teléfono; las pruebas simuladas no reemplazan esa comprobación.

Movimientos está separado en repositorio/contratos, alta rápida (`quick_add_sheet.dart`),
corrección (la misma hoja) y pantalla de historial. El alta es una sola vista (`movement_flow.dart`):
fijos arriba, el tipo, el importe (con comas de miles, `GroupedAmountFormatter`) y los botones de fecha
y nota; en medio, cuenta y categoría; abajo, el teclado entero y «Y otro» / «Guardar». El alto de las
teclas se ajusta a la pantalla (40–54 px); en una muy baja o con letra grande (más de 1.3) todo se
desliza junto. Al escribir la nota, el teclado del dispositivo ocupa el sitio del de la hoja. Cerrar,
volver o pasar a «Varios» con algo escrito pregunta antes; tras una respuesta incierta no, porque
quizá ya se guardó. «Repetir» abre esta hoja con los datos de un movimiento (`template`) y fecha de
hoy: es uno nuevo y se confirma al guardar.

La lista agrupa por día (`movement_groups.dart`) con neto diario por moneda, que no se enseña en un día
a medio cargar. Cada fila es `CategoryDot` + importe con signo (`movement_row.dart`,
`core/money_format.dart`), con la cuenta una sola vez, y abre el detalle en una hoja. Dos o más ajustes
de saldo del mismo día van en una fila que se abre; se reconocen por no tener categoría y por su nota
(«Ajuste de saldo»), porque el servidor no los marca de otra forma. Las categorías del alta se ordenan
por uso reciente a partir de los últimos 100 movimientos; el buscador de categorías es local. Consume
los endpoints compartidos de gastos, ingresos, transferencias, correcciones, anulación e historial de
revisiones.

Reglas de carga de la lista: cambiar un filtro hace **una** petición (cuentas y categorías solo se piden
al abrir y al actualizar). Mientras llega, las filas anteriores se atenúan y no responden; si falla,
desaparecen, para no dejar bajo un filtro lo que no le corresponde. Se pagina de 25 en 25; si una página
falla, se avisa al final y no se vuelve a pedir hasta tocar «Reintentar». Actualizar pide todo lo que ya
estaba cargado (en páginas de 100) para no perder el sitio. Anular y restaurar van en cola y no esperan
a que termine una actualización.
Las fechas del formulario/filtros usan la zona local
del dispositivo y se envían en UTC; Hasta incluye todo el día seleccionado.
El formulario solo ofrece recursos activos y transferencias de la misma moneda;
la creación conserva UUID y payload al reintentar respuestas inciertas.
La corrección conserva el tipo, el saldo inicial no se modifica desde este módulo
y viewer solo puede consultar. El cierre/caducidad de sesión elimina sus diálogos.

Estadísticas tiene repositorio con modelos tipados (`BigInt`), pantalla y widgets de
gráfica separados (`core/charts` para lo genérico; `flow_bars`, `category_breakdown` y
`stat_trio` en `features/statistics`). Periodos rápidos o rango propio con tramo automático
(diario hasta un mes, semanal hasta ~4 meses, mensual después), comparación con el periodo
anterior (`compare=previous`), barras de ingresos y gastos, tabla equivalente y reparto por
categoría. **Tocar una categoría abre su detalle por nota** (`category_notes_sheet.dart`, hoja
inferior): cuánto fue a «Netflix», «Spotify»… dentro de «Streaming», con importe exacto, parte y
veces; lo que no cabe en la lista sale como «Otros» y las notas vacías o largas como «Sin detalle»
(`GET …/statistics/category-notes`, ver `docs/statistics-settings.md`). Pide los datos al abrirse,
con el mismo periodo, cuenta y moneda que se ven, y ofrece reintentar si falla. Su botón principal,
«Ver los N movimientos», lleva a Movimientos ya filtrado (`MovementsPreset`); sin Movimientos
disponible no hay botón. Contra una API anterior a este endpoint la hoja muestra el error y el
botón sigue funcionando. Importes BigInt; solo las
coordenadas de dibujo pasan a double. Fechas civiles inclusivas, cuenta (también archivada);
la moneda se elige en el cliente (una a la vez) y la API usa la zona horaria del perfil. Al
cambiar de periodo se conserva el dibujo anterior atenuado y se ignoran las respuestas
atrasadas o de espacios abandonados. Acceso viewer.

Inicio (`features/home`, la pestaña «Billetera») es cuánto tienes, en qué cuentas y lo último que anotaste:

1. **Saldo total** (`home_balance.dart`), directo sobre el papel, con el selector de moneda (solo si hay más
   de una); el ojo de «Ocultar saldos» está en la barra de arriba. Tocarlo abre Cuentas. Debajo, la píldora
   de lo que queda del mes (`home_month.dart`), que abre Estadísticas: allí viven el resumen y sus gráficas.
2. **La billetera** (`home_wallet.dart`): las cuentas abiertas como tarjetas apiladas, la elegida delante y
   tres asomando. Se cambia deslizando o tocando una de atrás; tocar la de delante abre su detalle.
3. **Últimos movimientos** de la cuenta de delante, tres. Tocar uno abre su recibo ahí mismo
   (`movements/movement_detail.dart`, el de Movimientos), con corregir, anular y deshacer; «Ver los 63» abre
   Movimientos filtrado por esa cuenta y no sale si ya se ven todos.

**La tarjeta de delante** (`accounts/account_front_card.dart`, la misma que en el detalle de la cuenta) dice qué
es su cifra: «Saldo disponible»; «Debes», en positivo, si es una tarjeta de crédito en rojo; y «… aparte de tu
total» si la cuenta no suma. Lleva lo que entró y salió en el mes (lo que está en cero no se dice, y si no se
pudo leer tampoco) y un atajo: «Transferir» o, en una tarjeta de crédito con deuda, «Pagar», que abre una
transferencia hacia ella desde la última cuenta usada o, si esa no sirve, desde la de más saldo
(`payingAccount`). El atajo necesita permiso de escritura y otra cuenta de la misma moneda. Con los saldos
ocultos no se nota si hay deuda.

**El mazo se abre** tocando «2 de 7»: todas las cuentas en dos grupos, las que suman al total de arriba y las
que van aparte (según la moneda elegida), con las archivadas que aún suman en una línea; así el total siempre
cuadra con lo que se ve. Elegir una la deja delante y lo cierra; también «Cerrar» y Atrás. Abierto y cerrado son
la misma estructura (`_stacked` y `_fanned` solo dicen dónde va cada tarjeta), así que cada una viaja de un
sitio al otro. La escena de la temporada se retira mientras está abierto, porque se quedaría sin suelo.

**La cuenta de delante se recuerda** en este dispositivo (`UsageStore.frontAccount`,
`pisto.frontAccount.<espacio>`): la última que se trajo al frente o con la que se registró algo. Sin ninguna, la
de más saldo entre las que suman. «+» desde la billetera empieza con ella; desde otra pestaña, con la última
usada.

Peticiones: cuentas, categorías, el resumen del mes (`GET …/statistics`, del día 1 a hoy), los tres últimos de la
cuenta de delante y, con `limit=1` y `from` el día 1, su resumen del mes. Las dos últimas se repiten al cambiar
de cuenta; el resumen de cada una se guarda hasta la próxima recarga. Solo las cuentas son imprescindibles: si
falla el resumen se conserva el resto y se ofrece reintentar. `ResponseSnapshot` guarda también el mes de cada
cuenta, uno por cuenta.

Configuración integra perfil (nombre visible/zona IANA validada por API), datos
del espacio (nombre/moneda base, solo owner/admin) y tema local. El perfil es
editable también para member/viewer. La actualización del espacio refresca los
metadatos del selector sin convertir importes ni modificar historial; el módulo
se reinicia al cambiar de espacio y descarta respuestas tras ser desmontado.

Registro disponible desde el ingreso: correo, contraseña de al menos ocho
caracteres y confirmación, con visibilidad independiente. Usa Supabase Auth
compartido con la web. Si no hay sesión inmediata, muestra el aviso de confirmar
correo y limpia contraseñas; si Supabase entrega sesión, el controlador abre el
espacio. No se cambian políticas ni ajustes de confirmación de Supabase.

Pendiente: importación móvil y verificación integral con sesión real en Android. El importador web
existente no se duplica en esta etapa.

Referencias oficiales utilizadas: [Supabase Flutter](https://supabase.com/docs/guides/getting-started/quickstarts/flutter),
[flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage).
