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
  Estadísticas y Más. «Más» se explica en «Más y Mi perfil». La hoja de cuenta (el avatar de las
  demás pestañas) ofrece Mi perfil, espacio, tema y cerrar
  sesión. Los espacios se explican en «Espacios». Atrás vuelve a Inicio desde cualquier pestaña. «+» abre la hoja de registrar
  (`features/movements/quick_add_sheet.dart`), una sola vista que también sirve para repetir y para
  corregir. **El importe es un campo de texto que escribe el teclado de la hoja** (`AmountKeypad`,
  `TextInputType.none`): respeta el cursor y lo seleccionado, mantener «borrar» lo vacía y un teclado
  físico sigue funcionando. El del dispositivo solo sale para la nota y las búsquedas. El filtro
  `core/amount_input.dart` admite `.` y `,` como decimal (se guarda con punto), máximo 9 cifras y 2
  decimales, y **rechaza en lugar de recortar** (un importe nunca cambia en silencio; lo ambiguo
  pegado, como «12.345», se rechaza).
  **Una fila arriba**: el tipo (`movement_type_selector.dart`), «Anotar varios» como icono y la «×»; al
  corregir, «Corregir gasto» y la «×». El botón de guardar **dice qué falta** («Elige una categoría») en
  vez de quedarse apagado. Encima del importe hay un hueco fijo para el aviso de «Y otro» («Guardado ·
  Gasto de…»), y la fecha y la nota empiezan siempre en el mismo sitio: nada se mueve al elegir.
  **Categorías** (`category_tiles.dart`): nueve iconos en dos filas y «Todas» (o «Nueva», si ya se ven
  todas); en un teléfono bajo, una fila que se desliza. El orden es por uso y no cambia con la hoja
  abierta: se recuerda en el teléfono (`UsageStore.topCategories`, solo identificadores) y sale al
  instante; la primera vez se espera el historial hasta 1.5 s. «Todas» abre
  `movement_category_picker.dart`: las más usadas, el resto en grupos plegados y una búsqueda que ignora
  tildes. Desde ahí se **crea una categoría** («Crear «veterinario»») con `showCategoryEditor`, sin
  salir de la hoja ni perder lo escrito.
  **Lo que Pisto propone**, sin pisar nunca lo que la persona eligió: la última cuenta; la que suele
  usar con esa categoría (al menos 2 veces y más de la mitad, en la misma moneda); y la categoría que
  parece por la nota (`CategoryGuess`: lo que fue la última vez o el catálogo de palabras), marcada con
  ✦. **Adónde va una transferencia no se propone**: se elige, salvo que solo haya una posible.
  **Lo que quedará**: la cuenta elegida enseña «Quedan L…», o «Faltan L…» si no alcanza (avisa, no
  impide guardar); la que recibe, «Tendrá L…»; una de crédito, «Deberás L…». Al corregir se devuelve
  antes el importe original. Con los saldos ocultos no se enseña.
  **Carga**: las cuentas y categorías salen de la copia del teléfono (`fromSnapshot`) y se ponen al día
  con el servidor; el historial no bloquea nada. Los reintentos mantienen exactamente el mismo payload y
  el mismo identificador de operación.
  **Aviso al guardar** (`movement_saved.dart`): qué se guardó y «Deshacer», que anula el movimiento
  (`POST …/cancel`). Lo guardado con «Y otro» también se avisa, refresca y cuenta para la racha al cerrar; si
  fueron varios, sin «Deshacer».
  **Notas sugeridas** (`note_suggestions.dart`): junto al botón de la nota, bajo el importe, se ofrecen
  las notas que ya se escribieron en esa categoría (en transferencias, las de otras transferencias) y se
  ponen de un toque; al escribir la nota salen debajo como «Anotado antes». Es lo más cercano a una subcategoría sin cambiar el modelo: «Streaming» →
  «Netflix», «Spotify»… porque así se anotaron. **Fuente**: el servidor, sobre todo el historial
  (`GET /workspaces/:id/transactions/note-suggestions?kind=&categoryId=`, solo lectura, sin
  migración; `ApiMovementRepository.noteSuggestions`). La hoja pregunta una vez por tipo y
  categoría en cuanto se elige la categoría (o la cuenta de destino, en una transferencia), y lo guarda; tras «Y otro» olvida esa respuesta para volver a
  preguntar con lo recién anotado. **Respaldo**: mientras llega la respuesta, o si no llega (sin
  conexión, API antigua que responde 404), se calculan en el móvil con los últimos 100 movimientos que
  la hoja ya descarga para ordenar las categorías, así que siempre hay algo que ofrecer y al instante;
  una respuesta del servidor, aunque venga vacía, manda sobre la local, pero las que ya se veían siguen en
  su sitio y las nuevas van detrás. Las dos fuentes aplican las
  mismas reglas (`note_suggestions.dart` y `TransactionsService.noteSuggestions`, constante
  `MAX_SUGGESTED_NOTE_LENGTH`): solo notas de hasta 24 caracteres (una frase no se repite), sin
  anulados, «netflix» y «Netflix » cuentan como una (grafía más reciente), orden por veces usada y
  luego recencia, máximo 6, una sola línea desplazable. Un toque rellena la nota (se puede editar), otro sobre la misma la
  quita, y otra sugerencia la reemplaza. A medio escribir la fila se estrecha como un autocompletado
  y desaparece si lo escrito no coincide con ninguna, así una nota propia nunca se pisa. Va DEBAJO de
  la nota, igual que «Irá a Comida rápida ✦»: lo que aparece y desaparece mientras se escribe no mueve el
  campo. **Despliegue**: no hay
  migración. Conviene desplegar la API antes que la app, aunque no es obligatorio: contra una API
  antigua la app sigue ofreciendo las sugerencias de los últimos 100 movimientos.
  **Pestañas vivas**: cada pestaña se construye la primera vez que se abre y después se mantiene
  (`Offstage` + `TickerMode`: oculta no se pinta ni anima), así que conserva posición, filtros y
  periodo al volver. Los datos se actualizan **en segundo plano** (sin vaciar la pantalla y
  conservando lo que había si falla) cuando: se toca la pestaña activa; algo pudo cambiar los datos
  (se cerró el alta, o un módulo de «Más» **que cambió algo**: la pestaña visible al momento, las
  demás al mostrarse); o pasaron 5 minutos desde su última carga. Cada pantalla recibe un `Listenable refresh`.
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
- `lib/features/accounts`: la lista (`accounts_screen.dart`), la pantalla de una cuenta
  (`account_detail_screen.dart`, la misma desde la Billetera), el formulario (`account_form.dart`),
  `account_style.dart` (icono y color por tipo, sugerencia de tipo por nombre) y el asistente
  `account_classifier.dart`. Se explican en «Cuentas».
- `lib/features/categories`: la lista (`categories_screen.dart`), la pantalla de una categoría
  (`category_detail_screen.dart`), el formulario (`category_form.dart`), lo del mes
  (`category_month.dart`), 69 iconos (`category_icons.dart`), la paleta de colores
  (`category_palette.dart`), sugerencias por nombre (`category_suggestions.dart`) y el asistente
  `category_organizer.dart`. Se explican en «Categorías».
- `lib/core/motion`: el movimiento de la app (ver «Movimiento» abajo).
- `lib/core/catalogs`: monedas (con nombre en español) y zonas horarias para los selectores.
- `lib/core/widgets`: `EmptyState` (ilustración de monedas), `PickerField` y
  `showSearchablePicker` (listas con buscador), `HintBanner`, `ApplyBar`, `TintedDot`.
- `lib/features/settings`: Apariencia (los temas como pantallitas, modo, temporada y mascota) y
  Seguridad (ver [Bloqueo de la app](mobile-biometric-unlock.md)). Respaldos está en
  `lib/features/backups` (ver [Respaldos móviles](mobile-backups.md)).

El cambio de espacio o usuario desmonta la vista anterior. No se guardan
movimientos ni saldos en el dispositivo ni se usa una clave administrativa.
Los importes se procesan con BigInt; archivar una cuenta no elimina su saldo.
La sesión persistida y el tema son locales a cada instalación. No es modo offline.

## Movimiento

Toda animación propia **respeta «reducir animaciones»** (en Android, «Quitar animaciones»): se
calcula con `motionDuration(context, …)` o se comprueba `reduceMotion(context)`
(`MediaQuery.disableAnimationsOf`), y sin movimiento queda el estado final. Duraciones y curva salen
de `design/tokens.json` (`PistoMotion`).

**Dos curvas, según cuánto se mueve la cosa.** `PistoMotion.curve` (140–240 ms) es para cambios
pequeños en su sitio: un filtro, un segmento, una tecla. Hace cuatro quintos del camino en la
primera décima de segundo, así que **no sirve para recorridos largos**: se ven como un salto y no se
notan. Lo que cruza la pantalla —cambiar de pestaña, abrir una pantalla o una hoja, una tarjeta que
crece— usa `PistoMotion.travel` (`travelDuration`, 460 ms; de vuelta `travelBack`, 380 ms): arranca
suave, corre y frena largo, y a un tercio del tiempo va por la mitad. Lo que llega a su sitio (filas,
secciones) usa `PistoMotion.arrive` (420 ms). `PistoMotion.travelled(animation)` aplica `travel`
también de vuelta, con el mismo perfil. Las pruebas comprueban que a media animación el recorrido
siga a la vista, no solo que empiece y termine.

Piezas en `lib/core/motion`:

| Pieza | Para qué |
| --- | --- |
| `StaggeredEntry` | Entrada escalonada (fundido y subida de 28 px en 420 ms, 60 ms entre una y la siguiente) de la primera carga de listas y secciones; el retraso va dentro de la curva, sin temporizadores. No se repite al actualizar ni al desplazar. |
| `CountUp` | La cifra grande de Inicio «cuenta» al aparecer o al cambiar de moneda. Solo visual: usa `BigInt` exacto (nunca `double`), termina en el valor exacto y el lector de pantalla oye siempre el valor final. No cuenta si los saldos están ocultos. |
| `ContentTransition` / `ContentResize` | Transiciones de 200 ms entre pasos, filtros y vistas del Home, y expansión de grupos y tabla. Mantienen una sola vista activa, preservan foco/estado y omiten movimiento cuando se solicita reducir animaciones. Al retroceder un paso se invierte el desplazamiento. La selección de categoría usa una escala suave de 180 ms. |
| `Skeleton` / `SkeletonPage` | Esqueletos con la forma de Inicio, Estadísticas y Movimientos; un solo anuncio accesible en vez de decenas de bloques. |
| `Haptics` | `saved` (media) al guardar, `cancelled` (fuerte) al anular, `selection`. Nunca falla. |
| `showCelebration` | Tarjeta breve con el isotipo al guardar el **primer movimiento** del espacio (las aperturas de saldo no cuentan; si no se pudo leer el historial no se asume que esté vacío). No bloquea toques; se va sola. |
| `PistoPageTransitionsBuilder` | Cómo se abre una pantalla: la nueva **cruza toda la pantalla** desde la derecha (460 ms) y cubre a la de atrás, que se aparta un 28 % hacia la izquierda y se oscurece un 10 % **sin apagarse**, así nunca queda un instante vacío. Al volver, lo mismo al revés (380 ms). Vale para todas las plataformas. |
| `GrowPageRoute` / `pistoPageRoute` | Una tarjeta grande **crece hasta ser su pantalla** (520 ms) y al volver se encoge hacia ella (400 ms). Al nacer se funde con la tarjeta de verdad, para que no se vea una tarjeta en blanco. Quien navega llama a `pistoPageRoute(builder)`: si el toque dejó un origen (`PressOrigin`), la ruta crece desde ese rectángulo; si no, es una ruta normal. |
| `TabSwitcher` | Cambio de pestaña (420 ms), como páginas una al lado de otra: la elegida entra desde su lado cruzando toda la pantalla y la anterior sale por el otro, pegadas (sin fundidos: es lo que menos cuesta pintar). Las demás pestañas quedan montadas pero apagadas (`Offstage` + `TickerMode`), así conservan su estado y no gastan cuadros. |
| `showPistoSheet` / `SheetBackdrop` | Toda hoja se abre con `showPistoSheet` (nunca `showModalBottomSheet` directo): sube en 500 ms con `travel` y, mientras, la app **retrocede** detrás (escala 0.92 y esquinas redondeadas) siguiendo `SheetDepth`. |
| `playSpaceDeck` / `SpaceDeckStage` | Cambio de espacio, **la baraja** (≈ 1,6 s): lo que hay en pantalla se encoge hasta ser una carta (escala 0.8) y cae al mazo de abajo tomando el color de su espacio; por detrás asoman las de otros espacios. Del mazo salta, con impulso, la carta del espacio elegido, con su color, su icono y su nombre. Con la pantalla ya en el mazo (520 ms) se cambia de espacio por debajo; la carta espera en el centro lo que tarde el cambio (también mientras el teléfono pide la huella), crece hasta llenar la pantalla (380 ms) y se retira (320 ms) sobre el espacio nuevo. Si no se pudo entrar, vuelve al mazo y la pantalla de antes sube a su sitio. `SpaceDeckStage` va alrededor del navegador (`app.dart`): lo que se hace carta es todo lo que se ve, también la hoja que se está cerrando; sin baraja en marcha no pinta nada, y empezar o acabar una no vuelve a montar nada de la app. Sustituye al aviso «Ahora estás en…», que solo queda con «reducir animaciones». El lector de pantalla oye el nombre **cuando ya se entró**: si el espacio tiene protección y no se pasa, no se anuncia. |
| `FirstArrival` | La lista de una pantalla llega por partes la primera vez que hay datos, y nunca más: recargar no vuelve a montar las filas ni las anima, y las que se construyen después al desplazar aparecen en su sitio (`StaggeredEntry.enabledWhen` se pregunta al montar). |
| `EntryCurtain` (`staggered_entry.dart`) | Mientras la carta del cambio de espacio tapa la pantalla, lo que nace debajo **espera para entrar** (`EntryCurtain.whenLifted`): las filas de `StaggeredEntry`, la línea de `PaceChart` y las barras de `PeriodBars`. Así el contenido del espacio nuevo llega a la vista, fila por fila, cuando la carta se retira, y no a escondidas. La baraja lo destapa siempre, también si falla el cambio o la app se va a mitad. Una animación de entrada nueva que pueda nacer bajo la carta debe arrancar con `whenLifted`. |

Fuera de esa carpeta:

| Pieza | Para qué |
| --- | --- |
| `Sinks` / `Pressable` (`core/widgets/pressable.dart`) | Lo que se toca **se hunde** (0.94; las filas 0.97) en 110 ms y al soltarlo vuelve con un rebote a la vista. Un toque corto también se ve: termina de hundirse antes de soltarse. `Sinks` no captura el toque: escucha el puntero y suelta si el dedo se desplaza, para no pelear con las listas. Con `grows: true` anota en `PressOrigin` el rectángulo tocado (vale 2 s) para `pistoPageRoute`. |
| `LockCover` (`core/auth/lock_cover.dart`) | Al desbloquear, la pantalla de bloqueo se funde y se agranda (440 ms) sobre la app, como si se abriera, en vez de cortarse. La usan la biometría y la protección de espacio. |
| `PaceChart` (`core/charts/pace_chart.dart`) | La línea de Estadísticas **se dibuja** de izquierda a derecha (900 ms) y al final aparece el punto de hoy. Solo se repite cuando cambian los datos. |
| `PeriodBars`, `StatTrio` (`features/statistics`) | Las barras suben una tras otra (70 ms entre cada una) y las tres cifras cuentan (900 ms) al cambiar de periodo. |

**Regla de toques**: todo `InkWell` o `InkResponse` va dentro de un `Sinks` (salvo la barra de
pestañas y los segmentos, que ya tienen su propia respuesta). `test/motion_rule_test.dart` lo
comprueba, igual que comprueba que todo archivo que anima consulte `motionDuration` o
`reduceMotion`.

**Inicio**: cuando llegan los datos, el esqueleto no se corta: se funde sobre el contenido que
entra. Si en la espera se vio la tarjeta «Pisto se está despertando», no hay fundido (la tarjeta se
vería doble).

**Registrar**: la hoja llega por partes —importe, formulario, teclado, botones—, 70 ms entre cada
una, solo al abrirse. Se puede teclear mientras llegan. Si había un aviso en pantalla (por ejemplo
el de cambio de espacio), se retira al abrirla para no tapar la última fila del teclado.

**Título de la pestaña**: cambia «rodando» (el que se va sale antes de que entre el nuevo), así
nunca se ven dos títulos encimados.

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
| **Saldos y totales** (el ojo de la Billetera es el mismo interruptor) | Inicio entero (saldo, lo que queda del mes, cuentas, lo que entró y salió por la de delante, los importes de los últimos movimientos y lo que suma el aviso de «por confirmar»), saldo de cada cuenta en Cuentas (también al editarla: el campo sale vacío, y vacío no lo cambia), cifras de Estadísticas (total, trío, lectura de la barra, tabla, desglose y el eje de la gráfica) y los totales de la búsqueda de Movimientos. |
| **Cada movimiento** | El importe de cada movimiento (listas, detalle y revisiones), el neto de cada día y también los totales de la búsqueda (delatan lo mismo). |

La forma de las gráficas no se oculta (no dice cuánto es); sí su eje y sus textos. Se cambian en Más →
Seguridad → **Qué se ve sin querer** (`features/settings/exposure_section.dart`), en las pantallitas «Saldos» e
«Importes»; valen solo en el espacio abierto, salvo que se pida usar lo mismo en todos. Al importar un
respaldo también se respetan: la revisión sale con «••••» y un «Mostrar» que vale solo ahí, porque sin ver
los saldos no se pueden revisar.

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
y avatar. Con varios espacios (o uno protegido), debajo va el nombre del activo con un punto de su
color; tocar el título abre «Tus espacios», igual que «Cambiar espacio» en la hoja de cuenta.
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

Estadísticas: las barras van arriba, sin tarjeta, y son la navegación (tocar «nov» cambia toda la
pantalla). Debajo solo hay dos tarjetas: el resumen (Entró, Salió y Quedó, la diferencia en lempiras con
el periodo anterior y la línea acumulada día a día, punteada la anterior) y el desglose («Por categoría»
o «Por cuenta»). La diferencia se dice en dinero y con el nombre del periodo («L 1,920.00 menos que al 28
de noviembre»), no en porcentaje con dos fechas. En el desglose cada fila lleva el color de su categoría
o cuenta; el importe y la variación terminan donde termina la barra. Cuenta, moneda y otras fechas están
en el botón de filtros, que muestra el periodo.

**Campos de texto rellenos (globales, en `pisto_theme.dart`).** Un fondo tonal (`surfaceMuted`) de
esquinas redondeadas y sin contorno; la etiqueta flota dentro de la caja y solo el foco (tinta) y el
error (rojo) dibujan una línea en el borde inferior (`UnderlineInputBorder` con radio). Un campo que
solo lleva texto de ayuda (la búsqueda) pide su propio `contentPadding` para que el texto quede
centrado: el relleno por defecto reserva sitio para una etiqueta que ahí no existe. Los chips ya no
llevan palomita (`chipTheme.showCheckmark: false`): la selección es la píldora de tinta. El texto de
ayuda de `PickerField` admite hasta 3 líneas.

Cuentas y Categorías sustituyen la barra amarilla de ancho
completo por un «+» redondo (`IconButton.filled`, tooltip «Nueva cuenta» / «Nueva categoría») junto
al título.

Pantallas secundarias (revisadas una a una): **Espacios** es una hoja, no una pantalla (ver
«Espacios»). El **selector de cuenta del alta** usa filas planas, sin flecha en cada una, y
marca la elegida con un fondo tonal y una palomita de tinta (antes, tarjetas con borde y verde). La
**selección en las listas** es en tinta sobre un fondo tonal en todo el tema
(`listTileTheme.selectedColor` / `selectedTileColor`), como chips y barra inferior. Se revisaron y **se dejaron como estaban**:
asistentes de clasificar y organizar, buscador de zona horaria y
moneda, hoja de perfil, exportar e importar respaldo, «Acerca de», los avisos «sin tipo / sin icono»
y las pantallas vacías de primer uso: ya encajaban con el estilo (una sola acción principal por
pantalla, selección en tinta, sin cajas dentro de cajas).

Aplicado a todas las pantallas de la app móvil; los radios, las cifras tabulares y los campos son
globales.

## CRUD de cuentas y categorías

La app utiliza los endpoints existentes POST/PATCH de la API y solicita las listas
con `status=all`. Archivar no altera la información histórica. Owner/admin/member pueden escribir; viewer y roles desconocidos no
tienen controles de escritura. La API y PostgreSQL siguen validando los permisos.

La moneda de una cuenta solo se elige al crearla, entre las que la API acepta (`accountCurrencies`: HNL, USD
y EUR). El saldo se convierte a unidades menores con BigInt; al editarlo, la API anota la diferencia como un
ajuste (ver «Cuentas»).

Las categorías mantienen su tipo ingreso/gasto al editar. Sus iconos son identificadores de
lucide (los de la web) con un glifo Material equivalente en la app; la lista permitida vive en
`apps/api/src/categories/icon-catalog.ts` y un test móvil exige que ambas coincidan. Para
**añadir un icono**: agregarlo a esa lista de la API, a `categoryIconCatalog` (con etiqueta,
grupo, glifo y sinónimos) y, si la web debe dibujarlo, a `CategoryIcon.vue`; no hace falta migración.

### Categorías

**La lista.** «Gastos» e «Ingresos» llevan el total del mes. Cada fila dice cuánto y cuántos movimientos,
de mayor a menor; las que no se usaron van aparte y las archivadas, plegadas en una línea. Las cifras son las de
`/statistics` del mes hasta hoy, así que coinciden con Estadísticas. La lista espera hasta 3 s a que
lleguen, porque ordenarla después la movería bajo el dedo; si fallan, va por nombre y lo dice. Otra
moneda no se suma: «más $20.00». La lupa sale con más de 8 y busca en los dos tipos y en las archivadas.

**Una por dentro.** Lo del mes frente al anterior a estas alturas, en qué se fue (las notas), los últimos
cinco movimientos con su recibo, editar y archivar. Archivar no pregunta: se deshace desde el aviso, también
después de salir. El recibo y sus acciones son el mixin `MovementActions`, el mismo de una cuenta.

**El formulario.** Avisa si el nombre ya existe en ese tipo; si está archivada, ofrece restaurarla. Sin
cambios no escribe. Si al **editar** falla, los campos siguen abiertos: repetir un PATCH no duplica. Si al
**crear** no llega respuesta, se bloquean y solo se repite lo mismo con su `operationId`; de esa duda solo saca
un 400 o un 422. Quien sale con la duda provoca una lectura nueva, también desde Registrar.

**Lo que se sabe se ve al momento.** `CatalogController.put` cambia la fila con la respuesta del servidor y
descarta las lecturas pedidas antes; la lista se vuelve a pedir en silencio.

**Sin icono propio.** El aviso se puede quitar. Las que se dejan así se recuerdan por espacio en
`UsageStore.plainCategories` (solo en ese teléfono) y el aviso vuelve únicamente por otras nuevas.

**Letra grande.** Desde 1,2× (`largeText`) el importe baja bajo el nombre, también en `MovementRow`, que usan
todas las listas de movimientos. `WholeWords` encoge un título lo justo para no partir una palabra.

Los asistentes «Organizar categorías» y «Clasificar cuentas» proponen según el nombre pero no
guardan nada hasta «Aplicar»; guardan una a una (idempotente, con el mismo PATCH que el formulario),
informan los fallos sin detalles internos y se pueden repetir. Las cuentas solo cambian de tipo. Salir de
«Organizar categorías» mientras guarda termina la que va y dice cuántas quedaron.

`CatalogController` (cuentas y categorías) nunca quita la lista que ya se ve: `error` solo existe si no hay nada
que enseñar; lo que falle después (ponerla al día, archivar) queda en `failure` y se dice en un aviso.

### Cuentas

**La lista** enseña todas las cuentas a la vez, en el orden de la Billetera: una fila con la tarjeta en
miniatura (`AccountThumb`), el nombre, el tipo y el saldo; una deuda se dice («Debes»), no se escribe con signo.
Arriba, «Tu total» en la moneda del espacio, con cuánto se tiene y cuánto se debe, y las demás monedas aparte.
Dos grupos: las que suman a tu total y las que van aparte. Las archivadas son una línea al final que se abre, y
solo si hay; dice cuánto suman todavía, para que el total cuadre.

**Una cuenta** tiene una sola pantalla (`_accountPage` del shell): registrar, transferir, editar, análisis, lo que
entró y salió en el mes, sus movimientos (tocar uno abre su recibo ahí mismo) y, al final, «Archivar cuenta».
Archivar avisa de que el saldo seguirá contando, si es el caso, y deja «Deshacer» seis segundos. Archivada, solo
ofrece «Restaurar cuenta».

**El formulario** se ve en la tarjeta de arriba mientras se escribe; su botón «Diseño» lleva al icono, el color y
el fondo. El saldo se escribe sin signo con `AmountKeypad` y el signo lo dice la pregunta: en una tarjeta de
crédito es «¿Cuánto debes hoy?» y se guarda en negativo; el botón de debajo le da la vuelta. En una cuenta que ya
tiene saldo, cambiar el tipo no le cambia el signo. Al editarlo se dice de cuánto será el ajuste antes de guardar.

- Cerrar con algo escrito (×, Cancelar, Atrás o arrastrando) pregunta; mientras guarda, no se cierra.
- Si el saldo cambió en el servidor (409), se lee el nuevo, se conserva lo escrito y el siguiente intento va con
  otra operación: repetir el mismo fallaría siempre. Sin conexión para leerlo, «Guardar» vuelve a leerlo.
- «Otra» elegido a propósito (en el formulario o al aplicar el asistente) se recuerda en este dispositivo
  (`UsageStore.otherAccounts`, `pisto.otherAccounts.<espacio>`) y ya no sale en «cuentas sin tipo».

Falta, porque necesita la API: ordenar las cuentas y borrarlas.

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
teclas se ajusta a la pantalla (42–58 px); en una muy baja o con letra grande (más de 1.3) todo se
desliza junto. Al escribir la nota, el teclado del dispositivo ocupa el sitio del de la hoja. Cerrar,
volver o pasar a «Varios» con algo escrito pregunta antes; tras una respuesta incierta también, y dice
que se busque en Movimientos antes de registrarlo otra vez. En «Varios», volver al texto tras guardar una
parte quita los renglones ya guardados y conserva la operación de los que quedaron en duda. «Repetir» abre esta hoja con los datos de un movimiento (`template`) y fecha de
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

Estadísticas tiene repositorio con modelos tipados (`BigInt`), pantalla y piezas separadas
(`core/charts` para lo genérico; `statistics_period`, `pace`, `period_bars`, `stat_trio`,
`category_breakdown`, `account_breakdown`, `ranked_row` y `statistics_filters` en `features/statistics`):

- **Periodos** (`statistics_period.dart`): semana (de lunes a domingo), mes y año, en curso o ya
  terminados; además 30 y 90 días y un rango propio, que no tienen barras.
- **Comparación** (`comparisonFor`): el periodo en curso se compara con los mismos días del anterior
  (1–28 dic con 1–28 nov); uno terminado, con el anterior entero. Un día que el mes anterior no tiene se
  queda en su último día. No usa `compare=previous`, que resta días y mezclaba meses: pide el rango.
- **Peticiones**: al abrir, cuatro de estadísticas (el periodo, las barras, el anterior hasta la misma
  fecha y el anterior entero para la línea punteada) más cuentas y categorías. Tocar otra
  barra pide dos o tres; pasar a semana, mes o año pide también sus barras si no se habían visto. «Por
  cuenta» pide una por cuenta (también archivadas), solo al abrirlo.
- **Lo que se ve va junto** (`_View`): periodo, cuenta, comparación y cifras se cambian a la vez. Si un
  cambio falla se queda lo anterior, con su nombre, y un aviso para reintentar.
- **Moneda**: solo se recuerda la elegida a mano; si no, se usa la del espacio o la que tenga datos.
- `ResponseSnapshot` no guarda nada de esta pantalla: solo el mes con que abre Billetera.

**Tocar una categoría abre su detalle por nota** (`category_notes_sheet.dart`, hoja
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
atrasadas o de espacios abandonados. Acceso viewer. Lo que no tiene categoría se cuenta, pero no abre
detalle: la API lo pide por `categoryId` y no filtra los movimientos sin ella.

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

## Más y Mi perfil

`features/workspaces/more_screen.dart`, de arriba abajo:

1. **La píldora del espacio**, a la derecha del título (`_SpacePill`, en la barra): cambiar de espacio son dos
   toques. Ocupa el sitio del avatar, que en esta pestaña ya está justo debajo.
2. **La fila del perfil**, sin tarjeta: avatar, nombre y correo. Abre «Mi perfil».
3. **La franja ámbar** «3 avisos del banco por confirmar», solo si hay alguno. Sin ninguno, una fila «Avisos del
   banco · Al día» en la lista: es la única entrada para conectarlos. Quien solo mira el espacio no ve nada.
4. **Dos fichas vivas** (`more_tiles.dart`): Cuentas, con tus tarjetas apiladas como en la Billetera (la de
   delante y la segunda dicen su icono y su nombre; de la tercera asoma el color), y Categorías, con sus iconos.
   No enseñan importes. Al ponerse al día conservan lo que había; si falla, siguen abriendo su módulo.
5. **Una lista** (`core/widgets/row_card.dart`) con cómo está cada cosa a la derecha: Apariencia, Seguridad,
   Respaldos (solo si están conectados; en ámbar si el último tiene más de treinta días), Juegos y Acerca de
   Pisto. Con letra grande ese dato baja de línea.

**Mi perfil** (`features/profile/`) reúne avatar, correo, nombre, zona horaria, contraseña y «Cerrar sesión». Cada
dato se guarda en el acto: no hay un botón general que se pueda olvidar. El nombre y la contraseña se escriben en
una hoja (`FormSheet`) que pregunta antes de cerrarse con algo escrito y no se cierra deslizando, porque ese gesto
se salta la pregunta. La API exige un nombre: si falta, al elegir la zona se pide y van juntos. Lo guardado llega
al resto de la app por un `ValueNotifier` del contenedor, sin volver a pedir nada.

**Cambiar la contraseña** pide la actual y la comprueba con un ingreso antes de guardar la nueva: con el teléfono
desbloqueado en otras manos no basta con entrar aquí. **Cerrar sesión** pregunta siempre, también desde la hoja de
cuenta.

**Qué se vuelve a pedir al salir de un módulo.** `_open` entrega a cada pantalla un aviso `changed`; solo si lo
usa se ponen al día las pestañas. Un «Deshacer» tocado con la pantalla ya cerrada también cuenta. Los editores de
cuenta y categoría distinguen guardado, cerrado sin intentar e intento sin respuesta: en este último se vuelve a
leer. Con los espacios, solo se recarga todo si el activo desapareció.

**Las listas no saltan.** `CatalogController.loading` es solo la espera sin nada que enseñar: recargar con la
lista en pantalla la cambia al llegar la nueva, sin esqueleto y conservando el desplazamiento.

Falta, porque necesita la API: borrar la cuenta de usuario.

## Juegos

`features/games/`. Dos rompecabezas con partida del día (Equilibrio y La ruta del pisto) y Junta pisto, que va aparte
(`features/junta_pisto/`). Todo queda en el teléfono; el servidor no sabe nada de los juegos.

**La portada** (`games_screen.dart`): la racha, «Las de hoy» con su tablero de verdad en pequeño (`daily_tile.dart`),
Junta pisto y «Tus marcas», que solo sale cuando hay alguna.

**Cada partida es una sesión** (`puzzle_sessions.dart`): tablero, reloj y de qué día es. Hay una del día y una libre
por juego, y son las mismas en Más y en la espera del arranque.

- Se guardan en cada jugada, con sus «Deshacer» y sus pistas. La del día se descarta al cambiar de día.
- Al leer lo guardado, lo que ya se esté jugando manda. Una partida dañada se ignora y se empieza otra.
- El reloj se detiene al salir de la pantalla o de la app.

**La victoria se anota en cuanto se resuelve** (`puzzle_play.dart`), no al terminar la celebración: salir a media ola, o
que el servidor despierte en ese momento, no la pierde. Cuenta para el día de la partida, no para el de ahora.

**La racha y las marcas** (`games_store.dart`). Se guardan los últimos sesenta días y, si la racha es más larga, todos
los suyos. Una partida con pistas cuenta como resuelta, pero no como mejor tiempo. Cada nivel tiene el suyo.

**Las pistas dicen por qué.** En Equilibrio, la regla y las monedas en que se apoya (`EquilibrioPuzzle.next`); primero
corrige lo que esté mal. En La ruta respetan tu trazo si todavía se puede terminar (`RutaPuzzle.finish`), y si no,
quitan solo lo necesario. Todos los tableros de Equilibrio se resuelven deduciendo, también los difíciles.

**Los avisos.** Equilibrio espera a que se deje de tocar para marcar un error, porque para llegar a «gasto» se pasa por
«ingreso». La ruta explica cada casilla que se niega; arrastrando, solo las monedas. Con un lector de pantalla cada
casilla de los dos tableros se oye y se toca.

**Junta pisto** guarda el récord aunque se salga a media ronda. Las reglas dibujan lo que cae con el mismo pincel del
juego (`JuntaItemMark`), así que en Navidad enseñan la esfera.

Pruebas: `flutter test test/puzzles_test.dart test/game_sessions_test.dart test/games_test.dart
test/junta_pisto_test.dart`.

## Espacios

Todo pasa en una hoja, «Tus espacios» (`features/workspaces/spaces_sheet.dart`): tocar una fila usa ese espacio, su
lápiz lo edita y al final está «Nuevo espacio». Se abre tocando el título de cualquier pestaña, desde la píldora de
Más o desde la hoja de cuenta. Cambiar de espacio **deja en la misma pestaña** y lo dice («Ahora estás en Casa y
familia»); uno recién creado abre su Billetera, porque lo que sigue es su primera cuenta.

**Color e icono** (`space_style.dart`). `SpaceStyles` da a cada espacio su aspecto: lo elegido se guarda en el
teléfono (`UsageStore.spaceStyle`), porque el servidor no tiene ese campo; lo demás sale del nombre («Viaje» → avión)
y del orden en la lista. Lo crea `app.dart` y lo comparten el contenedor y la pantalla de bloqueo, que va por encima.

**El formulario** (`space_form.dart`) junta lo que guarda el servidor (nombre y moneda, solo owner/admin) y lo que es
de este teléfono (color, icono y «Proteger»); quien solo mira el espacio puede cambiar lo segundo.

- Se ofrecen HNL, USD y EUR: la API no crea espacios ni cuentas en otra moneda. Si un espacio quedó en otra, se ve la
  suya con un aviso. Cambiarla no convierte importes ni modifica el historial.
- Un rechazo del servidor deja corregir y reintentar. Solo al **crear sin respuesta** se bloquean los campos: se
  repite la misma operación, que no duplica; al salir se avisa y se vuelve a leer la lista.
- «Proteger» pide la huella al guardar y va primero: si no se confirma, no se guarda nada y el aviso sale junto al
  interruptor. En uno nuevo se protege ya dentro, para pedirla una sola vez.
- Abrirlo y salir no pide nada al servidor.

**La lista se pone al día por detrás** al abrir la hoja, así un espacio creado en otro teléfono aparece con su candado
funcionando. Una respuesta pedida antes de un cambio hecho aquí se descarta (`_spaceEdits`). Si cambia la moneda o el
permiso del activo, sus pestañas se vuelven a abrir (`_scope`) sin pantalla de carga.

Falta, porque necesita la API: borrar un espacio, invitar a alguien y llevar los colores a otro teléfono.

Registro disponible desde el ingreso: correo, contraseña de al menos ocho
caracteres y confirmación, con visibilidad independiente. Usa Supabase Auth
compartido con la web. Si no hay sesión inmediata, muestra el aviso de confirmar
correo y limpia contraseñas; si Supabase entrega sesión, el controlador abre el
espacio. No se cambian políticas ni ajustes de confirmación de Supabase.

Pendiente: importación móvil y verificación integral con sesión real en Android. El importador web
existente no se duplica en esta etapa.

Referencias oficiales utilizadas: [Supabase Flutter](https://supabase.com/docs/guides/getting-started/quickstarts/flutter),
[flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage).
