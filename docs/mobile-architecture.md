# App móvil (Flutter)

La app de Android e iOS, en `apps/mobile`. Esta guía dice dónde está cada cosa y las reglas que no se ven
leyendo un solo archivo. El comportamiento de cada pantalla lo fijan sus pruebas, en `apps/mobile/test`.

Guías aparte: [arranque](mobile-startup.md), [bloqueo de la app](mobile-biometric-unlock.md),
[respaldos](mobile-backups.md), [billetera de cuentas](mobile-account-wallet.md),
[estadísticas](statistics-settings.md) y [espacios](workspaces.md).

## Dónde está cada cosa

| Carpeta de `lib/` | Qué hay |
| --- | --- |
| `main.dart`, `app.dart` | Configuración e inicio. `app.dart` pone el tema, la puerta de sesión y, alrededor del navegador, lo que debe llegar también a hojas y diálogos: `PrivacyScope` y `SpaceDeckStage`. |
| `core/auth` | Sesión de Supabase guardada con `flutter_secure_storage`, bloqueo con huella, protección de espacios y la tapa de «recientes». Cerrar sesión es local: no cierra la de la web. |
| `core/api` | HTTP con el token, tiempo máximo y errores sin detalles privados (`api_client.dart`); la espera del servidor (`server_warmup.dart`) y la copia de lo último visto (`response_snapshot.dart`). |
| `core/theme` | El tema se arma en `pisto_theme.dart` desde `tokens.g.dart`, que se genera de `design/tokens.json`. `PistoColors` da los colores con significado (ingreso, gasto, saldo negativo). |
| `core/brand`, `core/mascot` | Logotipo en vector (`PistoLogo`, generado con `npm run brand`), la carga del arranque, la escena de temporada y la mascota. `MarvsSignature` es la firma de quien hizo la app: completa y con Bony al final de Acerca de Pisto; solo el nombre, pequeño, al pie de la pantalla de arranque, de donde se quita en la espera larga (`design/brand/marvs`). |
| `core/motion` | El movimiento de la app (ver «Movimiento»). |
| `core/charts` | La dona y la línea de Estadísticas, y sus formatos. |
| `core/widgets` | Piezas comunes: la barra inferior, `EmptyState`, `PickerField`, `HintBanner`, `Pressable`, `MoneyText`. |
| `core/` (archivos sueltos) | `privacy.dart` (ocultar importes), `usage_store.dart` (lo que recuerda este teléfono), `format.dart` (fechas en español), `money.dart` y `amount_input.dart` (importes), `catalog_controller.dart` (listas de cuentas y categorías). |
| `features/workspaces` | El contenedor con las pestañas (`workspace_shell.dart`), «Más» y los espacios. |
| `features/home` | La pestaña Billetera. |
| `features/movements` | La lista, el recibo y la hoja de registrar (`quick_add_sheet.dart`); «Varios» está en `batch/`. |
| `features/statistics` | Estadísticas y sus piezas. |
| `features/accounts`, `features/categories` | Lista, detalle, formulario y asistente de cada una. |
| `features/merchants` | El comercio que nombra una nota y su logo (`NoteDot`); la lista se genera. |
| `features/inbox` | Avisos del banco: «Por confirmar» y las llaves que los reciben. |
| `features/settings`, `features/profile`, `features/backups`, `features/about` | Apariencia y Seguridad, Mi perfil, Respaldos y Acerca de Pisto. |
| `features/games`, `features/junta_pisto` | Los juegos. |
| `features/auth` | Ingreso, registro y contraseña nueva. |

## Reglas que valen en toda la app

**Dinero.** Los importes son `BigInt` en unidades menores (centavos). Solo las coordenadas de un dibujo pasan
a `double`. El campo de importe (`core/amount_input.dart`) admite `.` y `,` como decimal, hasta 9 cifras y 2
decimales, y rechaza en vez de recortar: un importe nunca cambia en silencio.

**Los importes se pintan con `privacy`.** Siempre `privacy.total(...)`, `privacy.amount(...)` o
`privacy.summary(...)`, nunca `formatAmount` directo, para que «ocultar importes» no se salte (ver «Qué se
oculta»).

**El servidor manda.** Las finanzas se leen y se escriben solo por la API. El teléfono guarda una copia cifrada
de lo último visto (`ResponseSnapshot`: cuentas, categorías, el resumen del mes y los últimos movimientos)
para abrir al instante; se borra al cerrar sesión. No es un modo sin conexión. Las preferencias (tema, última
cuenta, colores de los espacios, juegos) viven en `UsageStore` y son de cada teléfono.

**Reintentos seguros.** Cada alta lleva un identificador de operación (UUID). Si la respuesta no llega, se
congela lo escrito y se repite exactamente lo mismo, que el servidor no guarda dos veces. Nunca se dice que
algo no se guardó por un simple tiempo agotado. Un rechazo definitivo (4xx, salvo 409) deja corregir. Al cerrar
un formulario con la duda se vuelve a leer la lista.

**Permisos.** Owner, admin y member escriben; viewer y cualquier rol desconocido no ven controles de
escritura. La API y la base de datos validan igual.

**Archivar no borra.** Cuentas y categorías se archivan y se restauran; no hay borrado. Lo archivado no se
edita hasta restaurarlo y su historia no cambia.

**Las pestañas siguen vivas.** Cada una se construye la primera vez que se abre y conserva posición, filtros y
periodo (`Offstage` + `TickerMode`: oculta no se pinta ni anima). Se ponen al día en segundo plano, sin vaciar
la pantalla y conservando lo que había si falla, cuando se toca la pestaña activa, cuando algo pudo cambiar los
datos o pasados 5 minutos. Cambiar de espacio descarta todas las pestañas ya vistas.

**Lo que pasa a cada rato no rehace pantallas.** Una pestaña oculta se queda como estaba hasta que se vuelve a
ver (`TabSwitcher` guarda su última versión). Desplazar avisa solo a las dos barras, con `ValueNotifier` en vez
de `setState` en `WorkspaceShell`. En Registrar, lo que se calcula con el importe va dentro de `_withAmount`:
si algo nuevo depende de la cifra y no va ahí, se queda atrás al teclear. `test/rebuild_budget_test.dart` cuenta
qué se reconstruye en los tres casos.

**Las listas no saltan.** `CatalogController` nunca quita la lista que ya se ve: `loading` es solo la espera sin
nada que enseñar y `error` solo existe si no hay nada; lo que falle después queda en `failure` y se dice en un
aviso. Con la respuesta de un guardado cambia la fila al momento (`put`) y descarta las lecturas pedidas antes.

**Fechas.** Formatos en español (`core/format.dart`); ninguna pantalla enseña una fecha ISO. Se eligen en la
zona del teléfono y se envían en UTC; «Hasta» incluye todo el día.

**Sesión.** Cambiar de usuario o cerrar sesión reconstruye el navegador y se lleva los diálogos abiertos.

**Aspecto.** La letra es Gabarito, incluida en `assets/fonts`. Los iconos son Lucide, la misma familia que la
web. El amarillo es solo color de acción: lo que Material pintaría con `primary` (foco, progreso) va en tinta.
Los importes de una lista usan cifras tabulares para alinearse. Toda hoja se abre con `showPistoSheet`.

**Letra grande.** Desde 1,2× (`largeText`) el importe baja bajo el nombre, también en `MovementRow`, que usan
todas las listas de movimientos. `WholeWords` encoge un título lo justo para no partir una palabra.

**Iconos de categoría.** Su identificador es el nombre de Lucide. La lista permitida vive en
`apps/api/src/categories/icon-catalog.ts` y una prueba móvil exige que coincida con `categoryIconCatalog`. Para
añadir uno: agregarlo en los dos sitios y, para la web, en `lib/categoryIcons.ts`. No hace falta migración, pero
la API se despliega antes: la anterior rechaza el icono nuevo.

**Logos de comercios.** Si la nota de un ingreso o gasto nombra un comercio conocido («Netflix»), la fila y el
recibo llevan su logo en vez del icono de la categoría (`NoteDot`); si nombra algo corriente («pizza»), su icono.
Una categoría sin icono propio que se llama como un comercio («Amazon») también lleva el logo (`CategoryDot`). La lista, los colores y los trazos salen de
`design/merchants` con `npm run merchants`, para las dos apps a la vez.

## Movimiento

Toda animación propia respeta «reducir animaciones»: se calcula con `motionDuration(context, …)` o se comprueba
`reduceMotion(context)`, y sin movimiento queda el estado final. Duraciones y curvas salen de
`design/tokens.json` (`PistoMotion`).

**Dos curvas, según cuánto se mueve la cosa.** `PistoMotion.curve` (140–240 ms) es para cambios pequeños en su
sitio: un filtro, un segmento, una tecla. Hace casi todo el camino en la primera décima de segundo, así que no
sirve para recorridos largos: se ven como un salto. Lo que cruza la pantalla (cambiar de pestaña, abrir una
pantalla o una hoja, una tarjeta que crece) usa `PistoMotion.travel` (460 ms; de vuelta, 380 ms). Lo que llega
a su sitio (filas, secciones) usa `PistoMotion.arrive` (420 ms). Las pruebas comprueban que a media animación el
recorrido siga a la vista, no solo que empiece y termine.

Piezas en `lib/core/motion`:

| Pieza | Para qué |
| --- | --- |
| `StaggeredEntry`, `FirstArrival` | Las filas y secciones llegan una tras otra la primera vez que hay datos. No se repite al actualizar ni al desplazar. |
| `EntryCurtain` | Lo que nace bajo la carta del cambio de espacio espera a que se retire para entrar (`whenLifted`). Una animación de entrada nueva que pueda nacer ahí debe arrancar así. |
| `CountUp` | La cifra grande de Inicio cuenta al aparecer. Usa `BigInt`, termina en el valor exacto y el lector de pantalla oye el final. No cuenta con los saldos ocultos. |
| `ContentTransition`, `ContentResize` | Cambios entre pasos, filtros y vistas, y grupos que se abren. |
| `Skeleton`, `SkeletonPage` | Esqueletos con la forma de cada pantalla y un solo anuncio para el lector. |
| `Haptics` | Vibración al guardar, anular y elegir. Nunca falla. |
| `showCelebration` | Tarjeta breve al guardar el primer movimiento del espacio. No bloquea toques. |
| `PistoPageTransitionsBuilder` | Una pantalla nueva cruza desde la derecha y cubre a la de atrás, que se aparta y se oscurece sin apagarse. |
| `GrowPageRoute`, `pistoPageRoute` | Una tarjeta grande crece hasta ser su pantalla. Quien navega llama a `pistoPageRoute`: si el toque dejó un origen (`PressOrigin`), crece desde ahí; si no, es una ruta normal. |
| `TabSwitcher` | Las pestañas pasan como páginas, una al lado de otra. |
| `showPistoSheet`, `SheetBackdrop` | La hoja sube y la app retrocede detrás. |
| `playSpaceDeck`, `SpaceDeckStage` | El cambio de espacio, «la baraja» (≈ 1,6 s): la pantalla se hace carta y cae al mazo; salta la carta del espacio elegido, espera lo que tarde el cambio (también la huella), crece y se retira. Si no se pudo entrar, vuelve al mazo y la pantalla de antes regresa. Con «reducir animaciones» queda el aviso «Ahora estás en…». El lector oye el nombre cuando ya se entró. |

Fuera de esa carpeta:

| Pieza | Para qué |
| --- | --- |
| `Sinks`, `Pressable` (`core/widgets/pressable.dart`) | Lo que se toca se hunde y vuelve con un rebote. `Sinks` no captura el toque, para no pelear con las listas. Con `grows: true` anota el origen para `pistoPageRoute`. |
| `LockCover` (`core/auth/lock_cover.dart`) | Al desbloquear, la pantalla de bloqueo se abre sobre la app en vez de cortarse. |
| `PaceChart`, `PeriodBars`, `StatTrio` | En Estadísticas la línea se dibuja, las barras suben una tras otra y las cifras cuentan. |

**Regla de toques.** Todo `InkWell` o `InkResponse` va dentro de un `Sinks`, salvo la barra de pestañas y los
segmentos. `test/motion_rule_test.dart` lo comprueba, y también que todo archivo que anima consulte
`motionDuration` o `reduceMotion`.

**Rendimiento.** No se mide en un emulador. En un teléfono: `flutter run --profile`, DevTools → Performance, y
que al desplazar Movimientos y abrir la hoja de registrar no haya cuadros de más de 16 ms de forma sostenida.

## Qué se oculta

`core/privacy.dart`: `PrivacyController` guarda dos preferencias de este teléfono y `PrivacyScope` las reparte
desde encima del navegador. Una pantalla suelta sin ámbito (en pruebas) no oculta nada.

| Preferencia | Qué oculta |
| --- | --- |
| Saldos y totales (el ojo de la Billetera es el mismo interruptor) | Inicio entero, el saldo de cada cuenta (también al editarla: el campo sale vacío, y vacío no lo cambia), las cifras de Estadísticas y los totales de la búsqueda de Movimientos. |
| Cada movimiento | El importe de cada movimiento, el neto de cada día y los totales de la búsqueda. |

La forma de las gráficas no se oculta; sí su eje y sus textos. Se cambian en Más → Seguridad
(`features/settings/exposure_section.dart`) y valen en el espacio abierto, salvo que se pida lo mismo en todos.
Al importar un respaldo la revisión sale tapada, con un «Mostrar» que vale solo ahí.

## Barra inferior

Una isla que flota sobre el contenido (`core/widgets/pisto_nav_bar.dart`), con las mismas opciones siempre y el
«+» en el centro exacto. La sección que se ve va rellena y, en la Billetera, con el color de la cuenta de
delante (`navTone` lo ajusta hasta que se lee).

- El contenido pasa por detrás (`Scaffold.extendBody`): cada pestaña deja al final el aire de
  `navBarClearance(context)`, no una medida fija.
- Al bajar por la lista la isla se encoge un poco y vuelve al subir.
- El «+» (`NewMovementButton`) abre el registro en Gasto y gira a «×» con la hoja abierta. Quien no puede
  registrar no lo ve.
- `pisto_nav_bar_test.dart` mide que el «+» queda centrado y que los nombres caben de 320 a 430 px.

## La espera del servidor

El servidor gratuito se duerme a los 15 minutos. Lo mide `core/api/server_warmup.dart` y la espera se cuenta
**a pantalla completa**: la mascota duerme sobre las tarjetas, dice cuánto falta y ofrece «Jugar mientras», que
abre los juegos. Al abrir la app es la cortina del arranque, que no se abre hasta que el servidor contesta
(ver `mobile-startup.md`); si se duerme con la app ya abierta, la misma pantalla entra fundiéndose
(`BootCurtain(returning: true)`). Al contestar dice «¡Listo!» y deja la app donde iba.

«Ver lo guardado» la quita y enseña lo último que llegó. Desde ahí, y siempre que no hay conexión, la espera
se cuenta en pequeño con las mismas palabras (`WakingText`): una tarjeta arriba de Inicio
(`features/home/home_wait.dart`) o una píldora sobre la barra en las demás secciones, nunca las dos a la vez.
Sin conexión no hay pantalla completa, porque no hay cuánto esperar y lo guardado sirve más; y una vez que se
pasó a la tarjeta ahí se queda hasta que el servidor conteste, para que la pantalla no vaya y venga con una
red que falla a ratos (`_waitDismissed` en el contenedor).

Con lo guardado a la vista, lo que se toca queda pedido: la opción de la barra late y se abre al despertar;
solo se recuerda lo último. El avance sale de lo que tardaron los últimos arranques en frío; sin una medida no
se da una cifra. Sin internet se sigue intentando mientras la app se vea.

## Mascota y temporadas

La mascota acompaña lo que la app hace: esperas, recargas, estados vacíos, errores y celebraciones. Su gesto se
hace una vez; solo en una espera sigue moviéndose (`PistoMascot(loop: true)`). Quien eligió no tener mascota ve
la «p» de la marca.

Una temporada cambia el color de acción (`design/tokens.json`), viste la «p» del logo y pone una escena junto
al total de Inicio (`core/brand/season_scene.dart`). La escena sale de detrás de la tarjeta que sigue, no
aparece si el total es tan largo que la tocaría y entra una sola vez. Una temporada nueva se dibuja ahí;
`season_scene_test.dart` comprueba que no asome donde no debe y con `--dart-define=PISTO_CAPTURES=<carpeta>`
guarda capturas para mirarla.

## Registrar un movimiento

Una sola hoja (`features/movements/quick_add_sheet.dart`, con la vista en `movement_flow.dart`) sirve para
registrar, repetir y corregir.

- **El importe lo escribe el teclado de la hoja** (`AmountKeypad`): respeta el cursor y un teclado físico sigue
  funcionando. El del teléfono solo sale para la nota y las búsquedas. Cada tecla redibuja la cifra, el botón
  de guardar y cómo quedará la cuenta; el resto de la hoja no.
- **Nada se mueve al elegir.** Lo que aparece mientras se escribe (la categoría sugerida, las notas) va debajo
  del campo. El botón de guardar dice qué falta en vez de apagarse.
- **Categorías** (`category_tiles.dart`): las más usadas primero. El orden se recuerda en el teléfono y no
  cambia con la hoja abierta. Desde «Todas» se puede crear una sin perder lo escrito.
- **Lo que Pisto propone**, sin pisar lo que la persona eligió: la última cuenta, la que suele usar con esa
  categoría y la categoría que parece por la nota (`CategoryGuess`), marcada como «sugerida». Adónde va una
  transferencia no se propone.
- **Lo que quedará**: la cuenta elegida dice cuánto queda, o cuánto falta si no alcanza (avisa, no impide).
- **Notas sugeridas** (`note_suggestions.dart`): las que ya se escribieron en esa categoría. Vienen del
  servidor (`GET …/transactions/note-suggestions`); mientras llegan, o si no llegan, se calculan con los
  últimos 100 movimientos. Las dos fuentes aplican las mismas reglas (`MAX_SUGGESTED_NOTE_LENGTH`).
- **Carga**: cuentas y categorías salen de la copia del teléfono y se ponen al día; el historial no bloquea.
- **Al guardar** (`movement_saved.dart`) se avisa qué se guardó, con «Deshacer», que lo anula.
- **Cerrar con algo escrito pregunta.** Tras una respuesta incierta, también, y dice que se busque en
  Movimientos antes de registrarlo otra vez.
- **Corregir** conserva el tipo y la hora original. «Repetir» abre la hoja con los datos de otro movimiento y
  fecha de hoy: es uno nuevo.

## Movimientos

- La lista agrupa por día (`movement_groups.dart`) con el neto diario por moneda. Dos o más ajustes de saldo
  del mismo día van en una fila que se abre; se reconocen por no tener categoría y por su nota, porque el
  servidor no los marca de otra forma.
- Todo lo que acota la lista va en una fila que se desliza (`MovementFilterBar`): la lupa y los filtros.
  Debajo, los totales (`MovementTotals`), que miden lo mismo con y sin filtros para que la lista no se mueva.
- **Carga**: cambiar un filtro hace una sola petición. Mientras llega, las filas anteriores se atenúan; si
  falla, desaparecen, para no dejar bajo un filtro lo que no le corresponde. Se pagina de 25 en 25. Actualizar
  pide todo lo que ya estaba cargado, para no perder el sitio.
- **Anular**: deslizar una fila la anula sin preguntar y ofrece «Deshacer»; desde el recibo, «Anular» sí
  pregunta. Anular y restaurar van en cola y no esperan a una actualización.
- El recibo y sus acciones son el mixin `MovementActions`, el mismo en Inicio, una cuenta y una categoría.

## Inicio

La pestaña Billetera (`features/home`): cuánto tienes, en qué cuentas y lo último que anotaste.

1. **Saldo total** (`home_balance.dart`) y, debajo, la píldora de lo que queda del mes, que abre Estadísticas.
2. **La billetera** (`home_wallet.dart`): las cuentas como tarjetas apiladas. Tocar «2 de 7» abre el mazo, con
   las que suman al total y las que van aparte, para que el total cuadre con lo que se ve. Abierto y cerrado
   son la misma estructura, así que cada tarjeta viaja de un sitio al otro.
3. **Últimos movimientos** de la cuenta de delante.

La tarjeta de delante (`accounts/account_front_card.dart`, la misma del detalle de una cuenta) dice qué es su
cifra («Saldo disponible», «Debes»…) y lleva un atajo: «Transferir» o, en una tarjeta de crédito con deuda,
«Pagar». La cuenta de delante se recuerda en el teléfono (`UsageStore.frontAccount`); sin ninguna, es la de
más saldo.

Solo las cuentas son imprescindibles: si falla el resumen del mes se conserva el resto y se ofrece reintentar.

## Estadísticas

`features/statistics`; el contrato con la API está en `statistics-settings.md`.

- **Periodos** (`statistics_period.dart`): semana, mes y año, además de 30 y 90 días y un rango propio, que no
  tienen barras. Las barras de arriba son la navegación.
- **Comparación** (`comparisonFor`): el periodo en curso se compara con los mismos días del anterior; uno
  terminado, con el anterior entero. No usa `compare=previous` de la API, que mezclaba meses: pide el rango.
- **Lo que se ve va junto** (`_View`): periodo, cuenta, comparación y cifras cambian a la vez. Si un cambio
  falla se queda lo anterior, con su nombre, y un aviso para reintentar.
- La diferencia se dice en dinero y con el nombre del periodo, no en porcentaje con dos fechas.
- Tocar una categoría abre su reparto por nota (`category_notes_sheet.dart`), y desde ahí, Movimientos ya
  filtrado (`MovementsPreset`).

## Cuentas y categorías

Usan los POST y PATCH de la API y piden las listas con `status=all`.

- **Cuentas.** La moneda solo se elige al crearla (HNL, USD o EUR). El saldo se escribe sin signo y el signo
  lo dice la pregunta: en una tarjeta de crédito es «¿Cuánto debes hoy?» y se guarda en negativo. Al editarlo,
  la API anota la diferencia como un ajuste, y se dice de cuánto será antes de guardar.
- **Si el saldo cambió en el servidor** (409), se lee el nuevo, se conserva lo escrito y el siguiente intento
  va con otra operación: repetir la misma fallaría siempre.
- **Categorías.** Mantienen su tipo al editar. La lista lleva lo del mes, con las cifras de `/statistics`, y
  espera hasta 3 s a que lleguen, porque ordenarla después la movería bajo el dedo.
- **Los asistentes** («Clasificar cuentas», «Organizar categorías») proponen según el nombre y no guardan nada
  hasta «Aplicar»; guardan una a una y se pueden repetir. Lo que se deja como está a propósito se recuerda en
  el teléfono y no se vuelve a ofrecer.
- Archivar una cuenta avisa si su saldo seguirá contando y deja «Deshacer».

Falta, porque necesita la API: ordenar las cuentas y borrarlas.

## Más y Mi perfil

`features/workspaces/more_screen.dart`: la píldora del espacio, la fila del perfil, la franja de avisos del
banco (solo si hay alguno), dos fichas vivas (`more_tiles.dart`: Cuentas y Categorías, sin importes) y una lista
con cómo está cada cosa (`core/widgets/row_card.dart`).

**Mi perfil** (`features/profile/`): cada dato se guarda en el acto, sin un botón general. El nombre y la
contraseña se escriben en una hoja (`FormSheet`) que pregunta antes de cerrarse con algo escrito. Cambiar la
contraseña pide la actual y la comprueba antes de guardar la nueva. Cerrar sesión pregunta siempre.

**Qué se vuelve a pedir al salir de un módulo.** `_open` entrega a cada pantalla un aviso `changed`; solo si lo
usa se ponen al día las pestañas. Los editores distinguen guardado, cerrado sin intentar e intento sin
respuesta: en este último se vuelve a leer.

Falta, porque necesita la API: borrar la cuenta de usuario.

## Juegos

`features/games/`: dos rompecabezas con partida del día (Equilibrio y La ruta del pisto) y Junta pisto
(`features/junta_pisto/`). Todo queda en el teléfono; el servidor no sabe nada de los juegos.

- **Cada partida es una sesión** (`puzzle_sessions.dart`): tablero, reloj y de qué día es. Hay una del día y
  una libre por juego, las mismas en Más y en la espera del arranque. Se guardan en cada jugada; una dañada se
  ignora. El reloj se detiene al salir.
- **La victoria se anota en cuanto se resuelve** (`puzzle_play.dart`), no al terminar la celebración. Cuenta
  para el día de la partida, no para el de ahora.
- **Racha y marcas** (`games_store.dart`): una partida con pistas cuenta como resuelta, pero no como mejor
  tiempo.
- **Las pistas dicen por qué.** Todos los tableros de Equilibrio se resuelven deduciendo.
- Con un lector de pantalla cada casilla se oye y se toca.

## Espacios

Todo pasa en una hoja, «Tus espacios» (`features/workspaces/spaces_sheet.dart`). Cambiar de espacio deja en la
misma pestaña; uno recién creado abre su Billetera.

- **Color e icono** (`space_style.dart`): se guardan en el teléfono (`UsageStore.spaceStyle`), porque el
  servidor no tiene ese campo; sin elegir, salen del nombre y del orden.
- **El formulario** (`space_form.dart`) junta lo que guarda el servidor (nombre y moneda, solo owner o admin) y
  lo que es de este teléfono (color, icono y «Proteger»). Cambiar la moneda no convierte importes.
- «Proteger» pide la huella al guardar y va primero: si no se confirma, no se guarda nada.
- La lista se pone al día por detrás al abrir la hoja. Una respuesta pedida antes de un cambio hecho aquí se
  descarta (`_spaceEdits`).

Falta, porque necesita la API: borrar un espacio, invitar a alguien y llevar los colores a otro teléfono.

## Acceso

Ingreso y registro usan Supabase Auth, el mismo de la web. Restablecer la contraseña envía el correo con
`resetPasswordForEmail` y responde igual exista o no la cuenta. El enlace vuelve a la app por
`pisto://auth-callback` (configurable con `AUTH_REDIRECT_URL`), que debe estar en las URL de redirección de
Supabase; `SessionController.recovering` enseña entonces la pantalla de contraseña nueva. En iOS falta
comprobar ese flujo completo en un teléfono.

## Atajos de Android

- **Acceso directo del icono** «Registrar gasto» (`core/shortcuts/app_shortcuts.dart`, plugin
  `quick_actions`): solo para quien puede registrar.
- **Mosaico de Ajustes rápidos y widget** (Kotlin, en `android/app/src/main/kotlin/…`): `QuickAddTileService` y
  `QuickAddWidgetProvider` lanzan el mismo intent que el acceso directo (`QuickAddLauncher`), así que llegan por
  `AppShortcuts.listen` sin Dart nuevo. No llevan datos y el bloqueo pasa primero. Si el espacio es de solo
  lectura, el contenedor avisa.

El mosaico y el widget compilan y sus pruebas de Dart pasan, pero no se han visto en un teléfono. Para
probarlos:

```bash
adb shell cmd statusbar add-tile com.marvinjgarcia.money_manager/.QuickAddTileService
```

## Ejecutar y comprobar

Los pasos para instalar y arrancar están en [desarrollo.md](desarrollo.md). Lo propio de la app:

- La configuración llega por `--dart-define-from-file=dart-defines.local.json`. Ese archivo lo genera
  `tools/prepare-mobile-config.mjs` (la tarea previa de F5 lo hace sola) y Git lo ignora. Reutiliza la URL y la
  clave pública de Supabase de `apps/web/.env`, admite valores propios en `apps/mobile/.env` y bloquea claves
  secretas. Las claves públicas van dentro de la app: nunca se sustituyen por credenciales administrativas.
- Por defecto la API es `http://10.0.2.2:3000/api/v1`, la dirección del equipo desde el emulador de Android. En
  el simulador de iOS, en debug, la app la cambia por `127.0.0.1`.
- En un teléfono Android por USB: `adb reverse tcp:3000 tcp:3000` y `API_BASE_URL=http://127.0.0.1:3000/api/v1`
  en `apps/mobile/.env`.
- Cambiar la configuración pide detener e iniciar la sesión: una recarga en caliente no la sustituye.

```bash
node tools/prepare-mobile-config.mjs   # desde la raíz
cd apps/mobile
flutter run --dart-define-from-file=dart-defines.local.json
flutter analyze
flutter test
```

Las pruebas usan datos y sesiones de mentira. La sesión real, lo que se guarda en el teléfono y la lectura de
la API se comprueban en un emulador o un teléfono.
