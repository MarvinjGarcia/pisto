# Plan de rediseño: identidad, móvil primero y publicación

Fecha: 2026-10-09 · Estado: **en curso, orientado a uso personal** (ver actualización abajo) ·
Decisión de origen: [ADR 0003](../decisions/0003-redesign-direction.md) ·
Diagnóstico: [web](web-audit.md) y [móvil](mobile-audit.md) (los IDs como MN1 o D1 salen de ahí).

Este documento detalla los hitos **10** (identidad y rediseño) y **11** (publicación en Google
Play) de `docs/plan.md`. Los tamaños (S, M, L) son orientativos y se revisan al terminar
cada fase: S ≈ un día de trabajo, M ≈ de dos a cuatro días, L ≈ una o dos semanas.

> **Actualización 2026-10-09 (uso personal).** El nombre es **Pisto** y deja de ser una puerta: las
> comprobaciones de tiendas y marca se hacen **solo si algún día se publica**. Por ahora la app es
> de uso personal, así que el **hito 11 (Google Play) queda pospuesto** junto con sus requisitos
> (eliminar cuenta, política de privacidad, firma de *release*, prueba cerrada). El `applicationId`
> actual se mantiene. Prioridad: lo que más duele a diario, empezando por la app móvil:
> 10.2 → 10.3 → 10.4 → 10.5 → 10.6 (sin eliminar cuenta) → 10.7 → 10.8.

## 1. Objetivo

Que registrar un gasto tome 4 toques o menos, que Inicio y Estadísticas respondan «¿cómo voy?»
con gráficas reales y que la app tenga identidad propia y movimiento cuidado. La web adopta
después los mismos tokens y patrones. La publicación en Google Play queda para más adelante.

## 2. Datos reales que condicionan el diseño

Ya importaste tu respaldo (hito 7): **1.324 movimientos, 7 cuentas y 47 categorías**. Esto
obliga a diseñar para esa escala y no para los 99 movimientos de las capturas:

- El selector de categorías no puede ser una rejilla de ocho iconos: necesita **frecuentes
  primero y buscador**.
- Todas las categorías importadas tienen el icono **General** y todas las cuentas el tipo
  **Otra**: las filas no pueden depender del icono; se usa el color de la categoría (viene
  del respaldo) con su inicial hasta que se asignen iconos (fase 10.6).
- Los movimientos con fecha sin hora se importaron a las **12:00**: las listas agrupan por
  día y no muestran la hora en la fila.
- La lista necesita carga continua, búsqueda y salto por mes.

## 3. Reglas de ejecución

**Puerta de salida de cada fase** (se suma a la de `docs/plan.md`):

1. `npm run check` (si hubo cambios web/API/SQL) y, en móvil, `flutter analyze` + `flutter test`.
2. Migraciones nuevas: `npm run db:migrate` (rollback) y después `-- --apply`; no editar las
   aplicadas.
3. Capturas `after-<fase>` con `tools/ux-audit` frente a `before`, sin datos reales.
4. Comprobación manual en el emulador `Pixel_6` con tu sesión real, hecha por ti (Claude no usa
   tus credenciales), con la lista de la fase.
5. Documentación de la fase actualizada y, si hubo decisión, ADR.

**Transversales**: contraste validado por script; objetivos táctiles ≥ 48 dp; fuente al 200 %
sin desbordes; TalkBack comprobado en alta rápida; respetar «reducir animaciones»; no
introducir datos personales en capturas, repositorio ni pruebas; pruebas de borrado de cuenta
solo con una cuenta creada para ello, nunca la personal.

## 4. Resumen y ruta crítica

| Fase | Contenido | Tamaño | Depende de | Hallazgos |
| --- | --- | --- | --- | --- |
| 10.0 | Línea base y verificación con sesión real | S | — | — |
| 10.1 | Identidad y fundación visual (nombre: Pisto) | M | 10.0 | MV1, V1, V2, V5, V6 |
| 10.2 | Arreglos rápidos y localización | S | 10.0 | ML1, ML2, MM3, MN3, MN4, MS1, MV3 |
| 10.3 | Navegación y estructura | M | 10.1 (tokens), 10.2 | MN1, MN2, MN5, MN6 |
| 10.4 | Alta rápida y lista de movimientos | L | 10.3 | MM1, MM2, MM4, MM5 |
| 10.5 | Inicio y Estadísticas con gráficas (+ API) | L | 10.4 | MD1, ME1, ME2 |
| 10.6 | Cuentas, categorías, ajustes y vacíos (+ API; eliminar cuenta, diferido al hito 11) | M | 10.4 | MC1, MC2, MS1, MV4 |
| 10.7 | Movimiento y pulido ✅ | M | 10.5, 10.6 | MV2 |
| 10.8 | Web (a–e) ✅ | L | 10.1 en adelante | L*, A*, N*, D*, M*, C*, E*, I*, S*, V* |
| 11 | Publicación en Google Play (**pospuesto**) | M + 14 días | hito 9, 10.4, 10.6, ADR 0004 | tabla de tiendas |

**Ruta de uso personal**: 10.2 → 10.3 → 10.4 → 10.5 → 10.6 → 10.7 → 10.8, con la fundación visual
de 10.1 aplicada por partes (tema y tipografía) según haga falta. **Si algún día se publica**
(hito 11): la prueba cerrada de 14 días y el hito 9 (API en HTTPS) pasan a ser la ruta crítica;
conviene reclutar testers con tiempo.

## 5. Hito 10: identidad y rediseño

### 10.0 Línea base y verificación con sesión real — S

- Primer commit de `docs/ux/`, `docs/decisions/0003`, `tools/ux-audit/` y `.gitignore`
  (lo decides tú).
- Verificación integral de Flutter con **sesión real** en `Pixel_6` (pendiente desde el hito 8):
  ingreso, Inicio, Movimientos, Estadísticas y Ajustes con tus 1.324 movimientos. Anotar
  fallos y rendimiento percibido en este documento.
- Ampliar `tools/ux-audit` con el perfil de datos **escala real**: 7 cuentas «Otra», 47
  categorías con icono General y colores variados, ~1.300 movimientos a las 12:00.
- Registrar la línea base de `npm run check`, `flutter analyze` y `flutter test`.

**Aceptación**
- [ ] Comprobaciones verdes y sus cifras anotadas aquí.
- [ ] Lista manual en emulador completada, con las incidencias numeradas.
- [ ] El perfil escala real genera capturas web y móvil sin errores.

### 10.1 Identidad y fundación visual — M (nombre: Pisto; sin puerta)

**Estado: hecha en lo que se ve y se usa, el 2026-10-10 (sin commit); quedan la familia de iconos y
el `applicationId`.** Falta la comprobación manual del usuario en el teléfono.

**Hecho**
- ✅ **Logo integrado.** El kit `pisto-brand-kit v1` (palabra «pisto» con la muesca en la «o», isotipo =
  la «o») se copió a `design/brand/v1` con su procedencia. En la app móvil se dibuja como vector
  (`PistoLogo`, sin dependencias) en la barra superior, el acceso y la pantalla de contraseña nueva; en
  la web, `PistoLogo.vue` con `currentColor` (tinta sobre claro, «claro» sobre oscuro). `npm run brand`
  regenera los trazos desde los másteres y `brand:check` los vigila.
  **Actualizado a v2 el 2026-10-10**: el logotipo no cambió, pero el isotipo pasó de la «o» a la «p»
  simple (ver ADR 0004). Se adoptó con `npm run brand`, que ahora también copia desde el kit los iconos
  de Android y los favicons de la web y deriva las marcas de arranque, y `brand:check` vigila que no
  se desvíen.
- ✅ **Icono de Android.** Capas adaptables (fondo, primer plano y **monocromática** para iconos
  temáticos), PNG heredados por densidad y fondo de arranque en papel/oscuro con el isotipo. **Compilado
  con la cadena real de Android** (APK debug; `aapt2` confirma que la app se llama «Pisto» y que el
  icono adaptable se resuelve) y visto en el lanzador de un emulador con Android reciente: sale como
  icono temático con la «o» y su muesca (con v2, la «p»). Web: `favicon.svg`/`.ico`, `apple-touch-icon`, título «Pisto»
  y `theme-color` claro/oscuro.
- ✅ **Tokens** en `design/tokens.json` (fuente única) → `tokens.generated.css` (web) y `tokens.g.dart`
  (móvil) con `npm run tokens`; `npm run tokens:check` comprueba que estén al día y **valida 54 pares de
  contraste** (texto 4,5:1; controles 3:1; series de gráficas) en ambos temas, y forma parte de
  `npm run check`.
- ✅ **Paleta y temas.** Papel y tinta cálidos, amarillo caléndula **solo** como color de acción, ingreso en
  verde, gasto en tinta, rojo para saldos negativos. Móvil: `ColorScheme` explícito (sin `fromSeed`) y temas
  de componentes (botones, campos, chips, hojas, diálogos, avisos…). Web: `theme.css` sobre los mismos
  tokens, sin renombrar ninguna variable. Foco y progreso en tinta (el amarillo no se ve sobre papel);
  los textos de acción usan `actionText`.
- ✅ **Tipografía.** **Figtree** (SIL OFL, cálida y legible, con cifras tabulares y todos los símbolos que
  usa la app), incluida como *asset*: TTF de 5 pesos en el móvil (≈ 200 KB) y fuente variable
  (`@fontsource-variable/figtree`) en la web. Sin descargas en ejecución.
- ✅ Sin restos del índigo anterior en el código ni en los textos; las flechas «▲▼» pasaron a «↑↓»
  (Figtree no trae las primeras y obligaban a descargar una fuente de respaldo).
- ✅ 200 pruebas móviles (16 nuevas del tema y el logo), web 45, API 41 + 20 e2e; capturas `after-10-1`
  (web y móvil, claro y oscuro) revisadas.

**Hallazgos durante la integración**
- Los chips seleccionados (píldora de tinta) perdían el texto: Flutter lee el color por `style.color`, no
  por un `WidgetStateTextStyle`. Corregido y cubierto por una prueba que mira el color realmente pintado.
- Las barras inactivas del gasto diario tenían ≈ 1,6:1 en oscuro; pasan a un tono que cumple 3:1.
- Un APK debug instalado por `adb` no arranca en el emulador de páginas de 16 KB («Could not prepare
  isolate»), pero `flutter run` sí: es del emulador, no de la app.

**Queda de 10.1**
- **Familia de iconos única.** No se hizo el mini-estudio (Lucide frente a Phosphor): el móvil sigue con
  iconos de Material y la web con Lucide. **Decidido en 10.7: se mantiene así** (los identificadores de
  categoría son nombres de lucide con un glifo Material equivalente).
- **`applicationId`** (permanente al publicar; hoy `com.marvinjgarcia.money_manager`): aplazado con el
  hito 11.
- Comprobaciones del nombre en tiendas, marca y dominio (aplazadas) y de **marca registrada** (el kit
  avisa de que no se hizo ninguna).
- Tokens de movimiento: usados desde 10.7 (móvil); la web los adopta en 10.8. Ficha social (`og:image`), manifiesto PWA y
  gráfico de ficha de Play se retoman en 10.8 y 11.

**Desviaciones respecto al plan original**
- El logo no es «p con moneda» ni lleva «mg»: se eligió el kit v1 (ver [ADR 0004](../decisions/0004-name-pisto.md)).
- La web adopta ya color, tipografía y logo (como pedía la aceptación), pero **no** se tocó su estructura.
- En la web, las cifras tabulares aún no se aplican; en el móvil ya se usan en listas y totales.

- **Nombre: Pisto** (elegido por el usuario el 2026-10-09; detalle en [naming.md](naming.md) y
  [pisto-board.html](pisto-board.html)). Lema: «Tu pisto, en orden» (desde el 2026-10-11; el anterior, «Mi dinero,
  Gestionado y Organizado», llevaba las iniciales M y G de la idea «Migo»); título de tienda «Pisto: control de gastos». Falta que el usuario busque el nombre exacto en
  Google Play y App Store y haga una búsqueda de marca; si algo choca, se reabre la lista.
  «Money Manager» queda descartado como marca (es el nombre de la app que reemplazas).
  Decisión en el [ADR 0004](../decisions/0004-name-pisto.md): nombre, etiqueta visible y
  `applicationId` (**permanente** tras publicar; hoy `com.marvinjgarcia.money_manager`).
- **Logo**: marca vectorial (SVG) en tinta, monocromo y sobre oscuro; icono adaptable de
  Android (capas y versión monocromática), favicon y 512 px de ficha. Legible a 16 px. Propuesta
  actual: icono = «p» con moneda (A); logotipo = «Pisto» con la «o» como moneda (C); versión grande
  (inicio y ficha) = moneda con **marca de ceca «mg»**, que lleva las iniciales de forma discreta.
- **Paleta** clara/oscura, partiendo de la [vista previa aprobada](style-preview.html): neutros
  cálidos; **color de acción** amarillo caléndula (aprobado); **color de marca** para logo e
  icono: **Tinta** (monocromo cálido, aprobado; ni índigo ni violeta); ingreso, gasto, aviso e
  información como colores semánticos; y al menos seis series de gráficos distinguibles.
- **Tipografía**: una familia variable de licencia libre, incluida como *asset* en web y móvil
  (sin descarga en ejecución), con cifras tabulares.
- **Iconos**: una sola familia para web y móvil (mini-estudio: Phosphor frente a mantener
  Lucide; verificar el paquete Flutter vigente).
- **Movimiento**: tokens de duración, curvas y muelles, y reglas de uso.
- **Tokens**: `design/tokens.json` como fuente única; `tools/design-tokens/build.mjs` genera
  `apps/web/src/assets/tokens.generated.css` y `apps/mobile/lib/core/theme/tokens.g.dart`;
  `contrast.mjs` valida los pares.
- **Temas**: `ColorScheme` explícito + `ThemeExtension` + temas de componentes en Flutter, y el
  tema web sobre los mismos tokens. Sin cambios de estructura todavía.

**Aceptación**
- [~] ADR 0004 con nombre, etiqueta y logo (hecho); `applicationId` y comprobaciones de disponibilidad pendientes.
- [x] El script de contraste pasa en ambos temas (54 pares: texto 4,5:1; componentes y series 3:1).
- [x] Web y móvil compilan con los tokens generados; no queda el índigo anterior como color de la app.
- [x] Capturas `after-10-1`: cambian color, tipografía y logo, no la estructura.
- [x] Las secciones de tema de `web-architecture.md` y `mobile-architecture.md` actualizadas.

*Si el nombre se retrasa*: 10.2 y 10.3 no dependen de él y pueden avanzar; solo el logo, los
iconos de la app y el `applicationId` esperan.

### 10.2 Arreglos rápidos y localización (móvil) — S

**Estado: hecha el 2026-10-09** (rama `rediseno-movil`, sin commit). Pendiente de la comprobación
manual en el emulador por el usuario.

- ✅ Localización a español: `flutter_localizations`, `locale` y `supportedLocales` (ML1).
- ✅ Fechas legibles con `intl` en `lib/core/format.dart` («9 oct 2026, 5:00 p. m.»), sin ISO en
  pantalla y con pruebas (ML2, parte de fechas).
- ✅ Filtros, formulario de movimiento y títulos de Ajustes con separación correcta; sin contadores
  de caracteres; botones de fecha con icono (MM3, MS1).
- ✅ Selector de espacio oculto si hay uno solo; nombre de la app «Pisto» (MN4, parte de MN3).
- ✅ Errores legibles en lugar de `error.toString()` y pantalla de arranque sin «F5 / VS Code» en
  *release* (MV3).
- ⏭️ **Pasa a otras fases**: moneda con símbolo y signo (10.4, con la lista de movimientos); título
  por pantalla y quitar el botón de refrescar (10.3, que reemplaza la barra superior).

**Aceptación**
- [x] Prueba de widget con `locale: es`: el selector de fecha y los tooltips salen en español.
- [x] Capturas `after-10-2` sin etiquetas recortadas; `flutter analyze` y `flutter test` verdes
  (48 pruebas: las 41 anteriores y 7 nuevas).

### 10.3 Navegación y estructura (móvil) — M

**Estado: hecha el 2026-10-09** (rama `rediseno-movil`, sin commit). Pendiente de la comprobación
manual en el emulador por el usuario.

- ✅ Barra inferior propia (`lib/core/widgets/pisto_nav_bar.dart`): **Inicio · Movimientos ·
  Estadísticas · Más**, con el botón flotante «+» acoplado al centro (MN1, MN2). «Más» agrupa
  Cuentas, Categorías y Configuración, que se abren a pantalla completa con su flecha de regreso.
- ✅ El menú lateral y el entero `_module` desaparecen (MN5). Orden de módulos corregido.
- ✅ Atrás vuelve a Inicio desde cualquier pestaña y solo sale desde Inicio; desde un módulo de
  «Más» vuelve a «Más».
- ✅ Hoja de cuenta desde el avatar (`profile_sheet.dart`): nombre, correo, espacio (solo si hay más
  de uno), tema y cerrar sesión (MN6). El avatar usa la inicial del nombre del perfil.
- ✅ Barra superior con el nombre de la app y sin botón de refrescar: tocar de nuevo la pestaña
  activa la refresca (MN3). Las pantallas conservan su propio título, sin duplicarlo.
- ✅ Se conservan las invariantes: el cambio de espacio o de usuario desmonta la vista anterior y sus
  diálogos privados.
- ✅ Extra: la interfaz `AuthGateway` expone `email`; el cargador de saldos ya no muestra el texto
  crudo de las excepciones.

**Desviaciones respecto al plan original**
- **No se usó `go_router`**: para barra inferior, botón «+» y Atrás basta el `Navigator` de Flutter
  con `PopScope`; ahorra una dependencia. Se añadiría solo si hacen falta enlaces profundos.
- **Las pestañas no conservan su estado** (filtros, posición): se reconstruyen al abrirse para no
  mostrar saldos o listas desactualizados tras escribir en otra pestaña. Se revisará en 10.4 con la
  carga continua de la lista, con una señal de refresco en lugar de reconstruir.
- **Versión de la app en la hoja de cuenta**: pendiente (necesita `package_info_plus`).
- El botón «+» abría todavía el formulario en diálogo; en 10.4 pasó a ser la hoja de alta rápida.

**Aceptación**
- [x] Atrás vuelve a Inicio y solo sale desde Inicio (prueba de widget; falta confirmarlo en el
  emulador).
- [x] Ningún módulo principal requiere más de un toque; «Más» agrupa el resto.
- [x] Pruebas de navegación, de limpieza al cerrar sesión y de la hoja de cuenta; capturas
  `after-10-3`; `flutter analyze` y `flutter test` verdes (56 pruebas).

### 10.4 Alta rápida y lista de movimientos — L

**Estado: hecha en su parte móvil el 2026-10-10** (rama `rediseno-movil`, sin commit). Pendiente de la
comprobación manual en el emulador por el usuario. **10.4b (API/BD) queda aparte**: búsqueda por
texto, restaurar una anulación y deslizar para anular con «Deshacer», porque necesitan una migración
que debe aplicar el usuario con sus credenciales.

**Hecho**
- ✅ Alta rápida (`quick_add_sheet.dart`, la abre «+») a pantalla completa desde 2026-10-17:
  control Gasto/Ingreso/Transferencia,
  **importe grande** (BigInt, máx. 9 dígitos y 2 decimales; *2026-10-11*: ya no es un teclado dibujado por la app sino un campo con el **teclado numérico del dispositivo**, porque se apilaba con el del teléfono al buscar una categoría o escribir una nota), categorías
  con círculo de color/inicial ordenadas por uso reciente (las 8 más usadas, «Ver todas (N)» y
  buscador), cuenta recordada por espacio (`usage_store.dart`, preferencia local no financiera),
  «Hoy · Ayer · Otra fecha», nota plegada y **«Guardar y añadir otro»**.
- ✅ Se conservan las reglas de dinero: UUID por intento, *payload* congelado al reintentar una
  respuesta incierta (5xx/red), desbloqueo solo ante un 4xx definitivo (no 409) y mensaje sin
  afirmar un rollback. Las transferencias solo ofrecen cuentas activas de la misma moneda.
- ✅ Lista de movimientos reescrita (`movements_screen.dart`, `movement_row.dart`,
  `movement_groups.dart`): agrupada por día con neto diario por moneda (solo ingresos y gastos
  activos), fila compacta con `CategoryDot`, importe con signo y color (ingreso en verde, gasto en
  tinta, anulado tachado), carga continua con pie «N movimientos en total», esqueletos, estado vacío
  con «Limpiar filtros», chips Todos/Gastos/Ingresos/Transferencias y hoja de **Filtros** con
  contador. Tocar una fila abre el detalle en hoja (Corregir · Anular · Cambios).
- ✅ Moneda con símbolo y signo (`money_format.dart`: «L 1,250.00», «−L 677.00»), pendiente desde 10.2.
- ✅ Capturas `after-10-4` revisadas (lista, detalle, filtros, alta vacía y rellena); `flutter analyze`
  limpio y 74 pruebas verdes (18 nuevas).

**Desviaciones respecto al plan original**
- **Frecuentes sin endpoint nuevo**: el orden por uso sale de los últimos 100 movimientos de la
  lista ya existente, no de `GET .../categories/usage?days=90`. Basta para uso personal; el
  endpoint sigue en 10.4b si el perfil de datos lo exige.
- **Búsqueda de movimientos** (`q`), **deshacer** y **«Corregir» con la hoja de alta**: *(resueltos
  en 10.4b, abajo)*.
- **Pestañas**: *(resuelto en 10.7)* ahora se conservan y se actualizan en segundo plano sin perder
  la posición ni los filtros.

**Alta (pantalla completa; la corrección conserva una hoja compacta)**
- Control segmentado Gasto/Ingreso/Transferencia; **importe grande** con teclado numérico.
- Categoría: **frecuentes de los últimos 90 días primero + buscador**, con color e inicial.
- Cuenta predeterminada = la última usada por espacio (preferencia local, no financiera).
- Fecha con «Hoy · Ayer · Otra»; nota plegada; «Guardar y añadir otro».
- Se mantienen las reglas actuales: UUID por intento, *payload* congelado al reintentar una
  respuesta incierta y nunca afirmar un rollback tras un tiempo de espera.

**Lista**
- Agrupada por día con subtotal; fila compacta con círculo de color/inicial, título (nota o
  categoría), cuenta e **importe con signo y color**, cifras tabulares; sin hora en la fila.
- Deslizar para anular con «Deshacer»; detalle en hoja (con «Cambios» legible); carga
  continua de 25 en 25; búsqueda y filtros con chips; esqueletos de carga.

**API y base de datos**: `GET .../transactions?q=`; `POST .../transactions/:id/restore`
(deshacer una anulación, con revisión «restore» y comprobación de las restricciones de
`transaction_revisions`); `GET .../categories/usage?days=90`. Migración nueva con pruebas SQL/RLS.

**Aceptación**
- [x] Del Inicio a un gasto guardado en **≤ 4 interacciones** con cuenta y tipo predeterminados:
  «+», categoría, importe (un dígito) y «Guardar» (`quick_add_test.dart`); cada dígito extra suma un toque.
- [x] Reintento tras respuesta incierta no duplica (misma operación y mismo *payload*; un 4xx desbloquea).
- [x] Deshacer restaura saldos exactos (API e2e + SQL); viewer no puede escribir. → hecho en 10.4b.
- [~] Con el perfil de escala real (1 324 movimientos, 47 categorías) la lista carga por páginas y el
  selector es usable (prueba con datos simulados y capturas; falta confirmarlo en el emulador).
- [ ] Fuente al 200 % sin desbordes y TalkBack leyendo hoja y filas: **pendiente de comprobar en el
  dispositivo** (las capturas `after-10-4` están hechas y las etiquetas semánticas verificadas en la
  versión web).

### 10.4b Búsqueda, deshacer y corrección en la hoja — M

**Estado: hecha el 2026-10-10** (sobre `main`, sin commit). Requiere **aplicar una migración** (ver
«Antes de usarla»).

**Hecho**
- ✅ **API**: `GET …/transactions?q=` busca en la nota, la categoría y el nombre de las cuentas, sin
  distinguir mayúsculas ni tildes (la misma tabla de equivalencias en PostgreSQL y en Node; los
  comodines `%` y `_` y la inyección son texto literal; también se encuentran «Transferencia» y «Saldo
  inicial» por su nombre). Combina con los demás filtros y con los totales.
- ✅ **API/BD**: `POST …/transactions/:id/restore` (`private.restore_transaction`, migración
  `20261010000200_transaction_restore.sql`): vuelve a contar el movimiento con los saldos exactos de
  antes, deja una revisión «restore», es idempotente, exige permiso de escritura, no restaura una
  apertura de saldo y **rechaza restaurar en una cuenta archivada** (hay que restaurar la cuenta antes).
- ✅ **Móvil, lista**: campo de búsqueda con espera de 350 ms y botón de borrar, estado «No encontramos
  movimientos con «…»» y «Limpiar filtros» también limpia la búsqueda; **deslizar para anular** sin
  confirmación con «Deshacer» (6 s); en el detalle, un movimiento anulado ofrece «Restaurar»; el
  historial nombra «Restauración».
- ✅ **«Corregir» usa la hoja de alta** en modo corrección (tipo fijo, datos rellenos, conserva la hora,
  PATCH sin operación, mismo reintento con datos congelados). El formulario clásico se eliminó.
- ✅ **«Acerca de Pisto»** en «Más» (logotipo, lema, versión instalada, qué guarda la app).
- ✅ **Pestañas coherentes**: tras anular, restaurar o corregir, Inicio y Estadísticas se actualizan al
  mostrarse (`onDataChanged`). De paso se corrigió que la lista de Movimientos no quitaba su
  suscripción al desmontarse.
- ✅ Pruebas: API 44 + 21 e2e (restaurar, buscar, permisos, cuenta archivada, apertura), la comprobación
  de la migración se ejecutó sobre PostgreSQL embebido, y 40+ pruebas móviles nuevas.

**Antes de usarla (en este orden)**
1. `node tools/migrate-database.mjs` (muestra lo pendiente; la migración es `20261010000200`) y luego
   `--apply`. Antes de desplegar la API: sin la función, «Deshacer» devuelve error.
2. Desplegar la API (la app nueva ya envía `q` y llama a `/restore`).
3. Reinstalar la app (se añadió un plugin: `package_info_plus`).

**Desviaciones**
- **`GET …/categories/usage?days=90`** no se hizo: el orden por uso sale de los últimos 100 movimientos y
  basta para uso personal; sigue abierto si el perfil de datos lo exige.
- **«Deshacer» tras «Anular» del detalle** también se ofrece (misma tira), además del deslizamiento.
- **Búsqueda por importe** (teclear «450») no está: el plan pedía nota, categoría y cuenta.

**Aceptación**
- [x] Deshacer restaura saldos exactos (API integración + comprobación de migración).
- [x] Un *viewer* no puede restaurar ni deslizar (API 403, prueba de widget).
- [x] Buscar «peña» encuentra «Pupusería La Peña» (prueba contra PostgreSQL).
- [ ] Probar en el teléfono: deslizar, «Deshacer», búsqueda con teclado y «Corregir».

### 10.5 Inicio y Estadísticas con gráficas (móvil + API) — L

**Estado: hecha el 2026-10-10** (sin commit). **Sin migración de base de datos**: los cambios de
la API son solo de consulta, así que basta con desplegar la API. **Hay que desplegarla antes
de usar el móvil nuevo**: la API anterior rechaza los parámetros `granularity` y `compare`
(400, `forbidNonWhitelisted`), y entonces Estadísticas muestra el error y Inicio conserva los
saldos pero sin gráficas. Pendiente de la comprobación manual en el emulador por el usuario.

**Hecho**
- ✅ API (`apps/api/src/statistics`): `granularity=day|week|month` con `series` (huecos en cero,
  semanas ISO, máximo 400 tramos), `compare=previous` y `GET .../balance-series`. `monthly` se
  conserva para la web. Cálculo de periodos en `periods.ts` (con pruebas propias).
- ✅ Inicio (`features/home`): saldo con selector de moneda y tendencia de 30 días, «Este mes»
  con variación, gasto diario (el día actual resaltado), reparto de las cinco mayores más
  «Otras», cuentas, últimos movimientos y «ocultar saldos» (persistente). Si una gráfica falla,
  el resto sigue y se ofrece reintentar; solo las cuentas son imprescindibles.
- ✅ Estadísticas (`features/statistics`): periodos rápidos y rango propio, barras de ingresos y
  gastos, comparación con el periodo anterior, tabla equivalente, reparto por categoría (dona y
  lista completa con variación) y paso a Movimientos filtrado (`MovementsPreset`).
- ✅ Accesibilidad: resumen textual de cada gráfica, lista/tabla equivalente, selección que se
  lee en una región viva y filas de categoría accesibles como botón (se detectó y corrigió un
  rol `progressbar` heredado de la barra decorativa). Con texto al 200 % no hay desbordes (prueba).
- ✅ Paleta de las donas validada con el script de la guía de visualización (la del preview
  aprobado no pasaba la separación para daltónicos y se sustituyó).
- ✅ `docs/statistics-settings.md` actualizado; capturas `after-10-5` revisadas en claro y oscuro;
  `flutter analyze` limpio y 113 pruebas móviles verdes (39 nuevas); API 37 + 19 e2e, web 45.

**Desviaciones respecto al plan original**
- **Sin línea de neto sobre las barras**: el preview aprobado no la tenía y una línea en tinta
  sobre barras en tinta no se distinguiría. El neto va en la lectura del tramo, en los tres
  totales y en la tabla.
- **Dona por posición, no por categoría**: los colores salen del orden (la mayor es naranja…), no
  de la categoría, porque las 47 importadas no tienen color. Cuando 10.6 les asigne uno se podrá
  pintar cada categoría siempre igual. La lista que acompaña a la dona lleva nombre e importe.
- **Comparación «mismo periodo anterior»**, no «mismo tramo del mes pasado»: en «Este mes» se
  compara con los días inmediatamente anteriores y la pantalla muestra las fechas.
- **Variación de gastos sin rojo**: el verde marca lo favorable y lo desfavorable va en tinta
  (el rojo queda para saldos negativos, como se acordó).
- **Moneda a la vez**: con varias monedas se elige una (la del espacio por defecto); nunca se
  suman ni se mezclan.
- Cifras de rendimiento medidas en PGlite local; falta repetirlas contra Supabase.

**Aceptación**
- [x] Pruebas SQL/API de rango, zona horaria, monedas, exclusión de transferencias, apertura y
  anulados en estadísticas, e inclusión de todo en el saldo (se contrasta con `account_balances`).
- [x] Las cifras de las gráficas coinciden con las de la tabla (la suma de la serie es el total,
  probado en la API); nada mezcla monedas.
- [~] Tiempos de respuesta con 1.300 movimientos documentados (PGlite; pendiente contra Supabase).
- [x] `docs/statistics-settings.md` actualizado (sustituye las barras HTML/CSS); capturas.

**API (plan original)**: `GET .../statistics` con `granularity=day|week|month` (límite de puntos documentado),
`compare=previous` (mismo periodo anterior de igual duración) y
`GET .../balance-series` (saldo por periodo y moneda, que incluye todas las entradas, a
diferencia de estadísticas). Se mantienen las reglas: zona horaria del perfil, lecturas con
RLS, monedas separadas, sin conversión.

**Móvil** (`fl_chart`)
- **Inicio**: saldo total con selector de moneda y *sparkline* de 30 días; «Este mes» con
  ingresos, gastos, neto y variación; gasto diario; donut de las cinco categorías principales
  más «Otras»; últimos movimientos; cuentas en carrusel; interruptor «ocultar saldos».
- **Estadísticas**: periodos rápidos, barras ingreso/gasto con línea de neto, desglose por
  categoría con paso a Movimientos filtrados, comparación con el periodo anterior, tooltips.
- Accesibilidad: cada gráfica con resumen textual y vista de lista equivalente.

**Aceptación**
- [ ] Pruebas SQL/API de rango, zona horaria, monedas, exclusión de transferencias, apertura y
  anulados en estadísticas, e inclusión de todo en el saldo.
- [ ] Las cifras de las gráficas coinciden con las de la tabla (prueba); nada mezcla monedas.
- [ ] Tiempos de respuesta con 1.300 movimientos documentados.
- [ ] `docs/statistics-settings.md` actualizado (sustituye las barras HTML/CSS); capturas.

### 10.6 Cuentas, categorías, ajustes, vacíos y eliminación de cuenta — M

**Estado: hecha el 2026-10-10, salvo eliminar cuenta (diferido al hito 11)** (sin commit). Pendiente
de la comprobación manual en el emulador y de **cuatro pasos tuyos** que el código no puede dar por
hechos (ver «Antes de usarla»).

**Hecho**
- ✅ **Catálogo de 69 iconos** (identificadores de lucide, para que la web pueda dibujar los mismos)
  agrupados en 9 grupos, con buscador por sinónimos y sin tildes. La única lista permitida es
  `apps/api/src/categories/icon-catalog.ts`; la base de datos solo valida el formato del
  identificador (migración `20261010000100_category_icon_catalog.sql`). Un test móvil compara su
  lista con la de la API, así que no pueden divergir.
- ✅ **Paleta de 16 colores con nombre** (sin amarillo ni rojo). Una prueba comprueba que el icono se
  lee con contraste ≥ 3:1 sobre su círculo en claro y oscuro, y que la marca de selección blanca
  también se ve.
- ✅ **Asistente «Organizar categorías»** (`category_organizer.dart`): propone icono y color según el
  nombre (70 reglas con unas 300 palabras en español, por tipo ingreso/gasto), muestra «Con propuesta» y «Sin
  propuesta», deja corregir cada una, guarda solo al pulsar «Aplicar» y tolera fallos parciales.
  Las que no reconoce no se tocan hasta que eliges icono y color tú.
- ✅ **Asistente «Clasificar cuentas»** (`account_classifier.dart`): efectivo, banco, tarjeta u otra
  por el nombre; solo cambia el tipo (nombre e inclusión en el total viajan igual, el saldo no se toca).
- ✅ Listas de **cuentas y categorías rediseñadas**: filas compactas con círculo de color/icono, saldo
  con símbolo (negativo en rojo de marca), menú por fila, filtros con chips y búsqueda cuando hay más de 8.
  Los formularios proponen icono, color y tipo mientras escribes y paran de hacerlo al elegir tú.
- ✅ **Ajustes**: zona horaria (93 zonas, por ciudad o país) y moneda (61, por nombre) en listas con
  buscador. La API acepta todas las zonas del catálogo (prueba contra Node y PostgreSQL).
- ✅ **Estados vacíos y primer uso** con ilustración y el siguiente paso: Inicio, Cuentas, Categorías,
  Movimientos y Estadísticas.
- ✅ **Acceso**: «¿Olvidaste tu contraseña?» con respuesta igual exista o no el correo, pantalla de
  contraseña nueva al abrir el enlace del correo, y fuera todo texto que mencionaba la web.
- ✅ 71 pruebas móviles nuevas (184 en total), incluida la de texto al 200 % de cada pantalla
  (que descubrió y corrigió tres desbordes); API 41 + 20 e2e; base de datos 3; web 45.

**Antes de usarla (en este orden)**
1. **Aplicar la migración** con tus credenciales: `node tools/migrate-database.mjs` (muestra lo
   pendiente) y luego `node tools/migrate-database.mjs --apply`. Incluye una comprobación de humo
   que se deshace. **Antes** de desplegar la API: sin ella la base rechaza los iconos nuevos.
2. **Desplegar la API** (también trae lo de 10.5).
3. **Supabase → Authentication → URL Configuration → Redirect URLs**: añadir `pisto://auth-callback`
   (en local ya está en `supabase/config.toml`). Sin esto el correo de restablecimiento no vuelve a la app.
4. **Reinstalar la app** (no basta con recarga en caliente): el manifiesto de Android cambió para
   recibir ese enlace. El redireccionamiento se puede cambiar con `--dart-define=AUTH_REDIRECT_URL=…`.

**Desviaciones respecto al plan original**
- **Eliminar cuenta** sigue diferido (solo lo exige publicar en tiendas): sin `DELETE /me` ni sus
  pruebas SQL/RLS. Las dos primeras casillas de aceptación de abajo dependen de él.
- **Sin colores libres**: el formulario ya no pide un hexadecimal; hay 16 con nombre. Un color
  importado fuera de la paleta se conserva y se ofrece como «Actual».
- **Los tipos de cuenta siguen siendo cuatro** (efectivo, banco, tarjeta, otra): ampliarlos exige
  tocar una restricción de la base de datos y no hacía falta.
- **El catálogo de iconos de la web** no se amplió: la web ya dibuja el genérico para lo que no
  conoce y su formulario se rediseña en 10.8.
- Las sugerencias son **reglas por palabras**, no un modelo: acertar tus 47 nombres depende de
  cómo se llamen; lo que no reconoce queda para elegir a mano (por diseño).

**Aceptación**
- [ ] Pruebas SQL/RLS del borrado de cuenta → **diferido con `DELETE /me`**.
- [ ] Flujo completo con una cuenta de prueba en el emulador → pendiente (borrado diferido; el
  restablecimiento de contraseña necesita correo y la configuración de arriba).
- [~] Ninguna de tus 47 categorías conserva «General» salvo que lo decidas: **hay que ejecutar
  «Organizar» sobre tus datos reales** (la app lo ofrece en cuanto ve categorías genéricas); las
  que el asistente no reconozca se eligen a mano.

**Plan original**

- **Cuentas**: icono y color por tipo; **clasificación guiada de las 7 importadas** (hoy «Otra»).
- **Categorías**: catálogo de ~60–100 iconos, paleta de color y **asignación guiada para las 47
  importadas** (sugerencia por nombre; hoy todas «General»).
- **Ajustes**: zona horaria y moneda con lista y búsqueda.
- **Vacíos y primera ejecución**: estados con ilustración y guía «crea tu primera cuenta».
- **Acceso**: «¿Olvidaste tu contraseña?» (restablecimiento de Supabase) y texto sin referencias
  a la web.
- **Eliminar cuenta** en Ajustes, con confirmación explícita. *Diferido al hito 11: solo lo exige la
  publicación en tiendas.*

**API y base de datos**
- Catálogo de iconos: el DTO sigue siendo la lista permitida; la comprobación SQL actual
  (`IN (...)` de diez valores) pasa a validar solo el formato de identificador (sin URLs ni
  SVG). Los clientes usan un icono seguro por defecto si no conocen el identificador.
  **Hecho** (69 iconos; ver arriba).
- `DELETE /me` mediante una función `SECURITY DEFINER` acotada, **sin `service_role`** en la
  API. Si eres el único propietario de un espacio sin otros miembros, el espacio se elimina;
  si tiene otros miembros, la operación se bloquea con un mensaje hasta transferirlo.
  Se invalidan las sesiones.

**Aceptación**
- [ ] Pruebas SQL/RLS: el borrado no deja filas huérfanas, no afecta a otros usuarios y la
  cuenta eliminada no puede volver a leer.
- [ ] Flujo completo probado en el emulador con una **cuenta de prueba** creada para ello.
- [ ] Ninguna de tus 47 categorías conserva «General» salvo que lo decidas.

### 10.7 Movimiento y pulido — M

**Estado: hecha el 2026-10-10** (sin commit; junto con 10.5, 10.6 y 10.1). Falta lo que solo se puede
comprobar en un teléfono: la sensación del movimiento y las mediciones de rendimiento (ver
«Aceptación»).

**Hecho**
- ✅ **Regla de movimiento** (`lib/core/motion`): toda animación propia respeta «reducir
  animaciones» (`motionDuration` / `reduceMotion`). Se revisaron las existentes (gráficas, barra de
  navegación, Estadísticas) y una prueba estática (`motion_rule_test.dart`) falla si un archivo nuevo
  anima sin usar esas ayudas. Duraciones y curva salen de `design/tokens.json` (nuevo `motionEase`).
- ✅ **Pestañas vivas**: se construyen al abrirse, se conservan (posición, filtros, periodo) y se
  actualizan en segundo plano —sin vaciar la pantalla ni perder lo que muestran si la actualización
  falla— al tocar la activa, tras guardar o cambiar algo, o pasados 5 minutos. Cambia de espacio y
  se descartan. Fundido corto al cambiar de pestaña (`TabFade`).
- ✅ **Transiciones**: eje compartido horizontal (`animations`) al abrir Cuentas, Categorías y
  Configuración.
- ✅ **Esqueletos** con la forma real de Inicio, Estadísticas y Movimientos, con un solo anuncio
  accesible; en lugar de ruedas de carga.
- ✅ **Entrada escalonada** de la primera carga de Inicio (7 bloques) y de las primeras filas de
  Movimientos; no se repite al actualizar ni al desplazar.
- ✅ **La cifra de Inicio cuenta** al aparecer y al cambiar de moneda (`BigInt` exacto, termina en el
  valor exacto, el lector de pantalla oye el final; no cuenta con saldos ocultos).
- ✅ **Háptica**: media al guardar, fuerte al anular; nunca falla ni bloquea.
- ✅ **Celebración** del primer movimiento del espacio (las aperturas de saldo no cuentan; si no se
  pudo leer el historial no se asume que esté vacío); dura 2,2 s, no bloquea toques.
- ✅ **Atajo del icono «Registrar gasto»** (`quick_actions`), solo para quien puede registrar; si la
  app se abre desde él, la hoja de alta se abre al cargar el espacio. APK de depuración compilado.
- ✅ **Oscuro y contraste**: `tokens:check` sigue en 54 pares sin incumplir; los esqueletos son
  decorativos y la tarjeta de celebración usa los colores del tema.
- ✅ 58 pruebas móviles nuevas (258 en total): primitivas de movimiento con y sin «reducir
  animaciones», pestañas vivas (estado conservado, actualización silenciosa, caducidad, cambio de
  espacio), atajo, primer movimiento, háptica, esqueletos y actualización en Inicio y Estadísticas.

**Desviaciones respecto al plan original**
- **Familia de iconos**: se decide **mantener Material en el móvil y Lucide en la web**; los
  identificadores de categoría siguen siendo nombres de Lucide con un glifo Material equivalente
  (ver `mobile-architecture.md`).
- **Una sola hoja para «Corregir» y el detalle del movimiento**: sigue **diferida** (alto esfuerzo;
  hoy el detalle abre el formulario clásico). Queda anotada para 10.8 o una pasada posterior.
- **Transición de detalle de movimiento con elemento compartido** (`Hero`/`OpenContainer`): no se
  hizo; el detalle es una hoja inferior y ya entra con la animación estándar del sistema.
- **Medición de rendimiento**: no se pudo hacer aquí (sin teléfono físico). Procedimiento en
  `mobile-architecture.md` → «Movimiento».

**Aceptación**
- [x] Ninguna animación ignora «reducir animaciones» (prueba estática + una prueba por pieza).
- [ ] Sin picos sostenidos de más de 16 ms al desplazar la lista y abrir la hoja (DevTools, modo
  *profile*) → **pendiente de medir en un teléfono físico**.
- [x] Contraste del modo oscuro validado (`npm run tokens:check`); capturas `after-10-7`
  (`output/ux-audit/mobile/after-10-7`, regenerables).
- [ ] Probar a mano en el emulador o teléfono: el atajo del icono (mantener pulsado), la vibración y
  la celebración (solo se ven con un espacio sin movimientos).

### 10.8 Web — L

Adopta los tokens y patrones ya probados en móvil. Subfases independientes:

| Subfase | Contenido | Hallazgos |
| --- | --- | --- |
| a. Estructura ✅ | Lateral colapsable agrupado, menú de usuario, selector de espacio condicional, `Ctrl/Cmd + K`, componentes accesibles (Reka UI). | N1–N6 |
| b. Movimientos ✅ | Lista agrupada, panel lateral de alta, filtros, diálogos propios en lugar de `window.confirm`, avisos con «Deshacer». | M1–M7 |
| c. Resumen y Estadísticas ✅ | Gráficas propias (SVG/CSS), mismos contratos de API. | D1–D3, E1–E4 |
| d. Landing y acceso ✅ | Landing corta (hero con maqueta animada, tres beneficios, CTA), login con recuperación de contraseña y pantalla de contraseña nueva. **Las páginas públicas `/privacidad` y `/eliminar-cuenta` quedan pospuestas con el hito 11.** | L1–L3, A1–A3 |
| e. Resto ✅ | Cuentas, categorías, importar (selector y arrastrar), configuración, estados vacíos. | C1–C4, I1, S1–S2, V* |

**Estado: hecha el 2026-10-10** (sin commit; el trabajo se hizo directamente sobre `main`). Detalle de
la arquitectura resultante en [`web-architecture.md`](../web-architecture.md).

**Hecho**
- ✅ **Estructura (a)**: lateral plegable en *Diario* y *Gestionar*, menú de cuenta con tema y espacio
  (el selector de espacio solo aparece con más de uno), paleta `Ctrl/Cmd + K`, barra inferior en
  móvil con «+» central y panel de registro global. La cabecera pública solo se ve fuera del espacio.
- ✅ **Movimientos (b)**: lista agrupada por día con neto, búsqueda (`q`, sin tildes), filtros en
  panel, detalle, anular con diálogo propio y «Deshacer», restaurar, corregir, «Cargar más».
- ✅ **Inicio y Estadísticas (c)**: saldo que cuenta, tendencia, gasto diario, mes con variación,
  categorías, cuentas; períodos, comparación, barras por tramo, vista de tabla; ocultar saldos.
- ✅ **Landing y acceso (d)**: «Sabe a dónde se va tu pisto.», maqueta con la interfaz real y datos de
  ejemplo, tres beneficios y cierre; acceso con errores junto a cada campo, estado «procesando» con
  indicador, **«¿Olvidaste tu contraseña?»** (`resetPasswordForEmail`, misma respuesta exista o no el
  correo) y `/restablecer` con la contraseña nueva (o «Este enlace ya no sirve»).
- ✅ **Cuentas (e)**: total por moneda (solo activas incluidas, igual que Inicio), tipo con icono y
  color, menú «⋯», hoja de alta/edición, archivar con confirmación y «Deshacer».
- ✅ **Categorías (e)**: Gastos/Ingresos, **69 iconos** agrupados con buscador y **16 colores con
  nombre** (los de la app móvil; una prueba vigila que coincidan), vista previa.
- ✅ **Importar (e)**: arrastrar y soltar, validación inmediata, revisión en tarjetas (sin tablas ni
  texto técnico) y confirmación con diálogo propio.
- ✅ **Configuración (e)**: perfil y espacio; zona horaria y moneda con selector de búsqueda; ya no
  repite el selector de tema; el nombre visible se actualiza en el menú sin recargar.
- ✅ **Accesibilidad y movimiento**: foco en tinta, errores enlazados al campo, `prefers-reduced-motion`
  respetado (regla global y retardos de la maqueta), objetivos de 44 px, botón primario no disponible
  legible (no amarillo a medias).
- ✅ Pruebas: la web pasa de 25 a más de 190 (ver `web-architecture.md` → Pruebas).

**Desviaciones respecto al plan original**
- **Gráficas**: se hicieron con SVG/CSS propios en lugar de ECharts (cinco formas; menos peso y el
  mismo comportamiento: lectura con puntero o flechas, vista de tabla, no solo color).
- **`/privacidad` y `/eliminar-cuenta`**: pospuestas con el hito 11 (uso personal).
- **«Corregir»**: en la web reutiliza la hoja de alta en modo edición (el detalle es una hoja aparte,
  de lectura); en el móvil ya ocurría igual desde 10.4b.
- **Flujos de «Clasificar cuentas» y «Organizar categorías»** (10.6, móvil): no se trasladaron; el
  tipo y el icono se editan una a una en la hoja de cada cuenta o categoría.

**Aceptación común**
- [x] Presupuesto de peso medido y vigilado: `npm run bundle:check` (inicial ≤ 170 KB gzip, total ≤ 300 KB;
  hoy ≈ 136 / 225 KB).
- [x] Recorrido completo con teclado y `prefers-reduced-motion` respetado (pruebas de teclado en
  menús, selectores, paleta y diálogos).
- [x] Capturas `wip-10-8*` revisadas en escritorio, móvil, claro y oscuro (regenerables con
  `node tools/ux-audit/web/capture.mjs <etiqueta>`; no se versionan).
- [x] `npm run check` verde; `web-architecture.md` actualizado.
- [ ] **Solo tú**: añadir `<origen de la web>/restablecer` a las *Redirect URLs* de Supabase Auth
  para que el enlace de recuperación funcione; y probar a mano la recuperación con un correo real.

## 6. Hito 11: publicación en Google Play (pospuesto)

*Pospuesto el 2026-10-09: la app es de uso personal por ahora. Se conserva el plan para cuando se decida
publicar.*

| Paso | Contenido | Aceptación |
| --- | --- | --- |
| 11.0 Prerrequisitos | Hito 9 completo (API pública en HTTPS, secretos, costos, revisión de seguridad, exportación/restauración); ADR 0004; cuenta de desarrollador de Play (el tipo determina si aplica la prueba cerrada); **12 testers reclutados** con cuenta de Google. | Cada punto confirmado por escrito aquí. |
| 11.1 Compilación reproducible | Clave de subida fuera del repo + Play App Signing; `--dart-define-from-file` con valores públicos de producción; retirar `dart-defines.local.json` de los *assets* de *release* (se mantiene en *debug*); AAB; política de `versionName`/`versionCode`; revisión de R8; `docs/release-android.md`. | AAB desde un clon limpio con un comando documentado. |
| 11.2 Cumplimiento | Política de privacidad pública (`/privacidad`); eliminación de cuenta dentro de la app y desde `/eliminar-cuenta`; formulario de seguridad de los datos; clasificación de contenido; público objetivo; declaraciones para apps financieras si aplican; nivel de API objetivo vigente. | Sin advertencias en Play Console. **Confirmar el texto vigente de Google**: parte de lo anotado viene de resúmenes de terceros. |
| 11.3 Ficha | Nombre, descripciones en es-419 (inglés opcional), icono 512, gráfico 1024×500, capturas generadas con datos de ejemplo mediante `tools/ux-audit`. | Ficha completa y sin datos reales en ninguna imagen. |
| 11.4 Pruebas | Pista interna → **cerrada con ≥ 12 testers durante 14 días seguidos** (verificar la regla vigente) → correcciones con compilaciones nuevas → solicitud de acceso a producción → lanzamiento escalonado. | Conteo de testers visible durante 14 días; solicitud enviada. |
| 11.5 Operación | Decidir si se añade reporte de fallos (si se añade, se declara en la ficha), canal de soporte, cadencia de versiones y copia/recuperación. | Decisiones anotadas en el ADR 0004 o uno nuevo. |

Notas: la cuenta de desarrollador y el pago son tuyos; el `applicationId` definitivo debe estar
fijado antes de 11.1; iOS queda fuera.

## 7. Cambios de API y base de datos

| Cambio | Fase | Detalle |
| --- | --- | --- |
| Búsqueda de movimientos | 10.4b | `q` sobre nota, categoría y cuenta. |
| Restaurar movimiento anulado | 10.4b | `POST .../transactions/:id/restore`; revisión «restore»; saldos recalculados. |
| Uso de categorías | 10.4b (opcional) | `GET .../categories/usage?days=90` (frecuentes). |
| Granularidad y comparación | 10.5 (hecho, sin migración) | `granularity`, `compare=previous` en estadísticas. |
| Serie de saldo | 10.5 (hecho, sin migración) | `GET .../balance-series`. |
| Catálogo de iconos | 10.6 | Lista permitida en el DTO; SQL valida solo el formato. |
| Eliminar cuenta | 10.6 | `DELETE /me` con función `SECURITY DEFINER` acotada. |

Cada cambio incluye migración nueva (versión mayor que `20261009000700`; la de 10.6 es
`20261010000100_category_icon_catalog.sql`), pruebas SQL/RLS,
pruebas e2e de la API y actualización del contrato en `docs/`.

## 8. Riesgos

| Riesgo | Mitigación |
| --- | --- |
| El rediseño crece sin fin. | Fases cerradas con aceptación; lo nuevo entra al hito 12. |
| La prueba cerrada de 14 días retrasa el lanzamiento. | Reclutar testers en 10.0; arrancar en cuanto 10.4 y el hito 9 estén listos; seguir mejorando en paralelo. |
| El nombre elegido choca con otra marca o no está disponible. | Lista corta y comprobaciones antes del ADR 0004; el `applicationId` se fija solo al final de 10.1. |
| ECharts u otras librerías pesan demasiado. | Importación por módulos, presupuesto medido en 10.8 y alternativa (Unovis) valorada antes de adoptar. |
| `DELETE /me` borra datos por error. | Función acotada, pruebas RLS, ensayo solo con cuenta de prueba, confirmación explícita. |
| Las capturas en navegador no reflejan Android. | Comprobación manual en emulador en cada puerta; teléfono físico si hay uno. |
| Divergencia entre web y móvil. | Una sola fuente de tokens y el mismo contrato de API. |

## 9. Fuera de alcance (hito 12 propuesto)

Funcionamiento sin conexión (cola local sobre el `operationId` idempotente), bloqueo biométrico,
widgets de pantalla de inicio, iOS, importación desde móvil, presupuestos, recurrencias y
gestión de miembros. Se evalúan después del primer lanzamiento.

## 10. Decisiones pendientes

1. **Nombre: Pisto**, pendiente de que el usuario confirme las búsquedas en tiendas y de marca
   (puerta de 10.1; ADR 0004).
2. **Forma del logo** (los colores ya están aprobados: Tinta para la marca y amarillo para la
   acción): A, B o C de [pisto-board.html](pisto-board.html); propuesta: A para el icono y C para
   el logotipo.
3. **Familia de iconos** (resultado del mini-estudio de 10.1).
4. **Tipo de cuenta de desarrollador de Play** (11.0).
5. **Reporte de fallos** y qué declarar (11.5).
