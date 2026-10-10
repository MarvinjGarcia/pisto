# Auditoría UX/UI de la app móvil (Flutter)

Fecha: 2026-10-09 · Alcance: `apps/mobile` (login, registro, 6 módulos, formulario de movimiento) ·
Estado: diagnóstico, sin cambios en la app. Complementa [web-audit.md](web-audit.md). Los
identificadores (MN1, MM2…) sirven para referenciar hallazgos desde el plan de rediseño.

## Resumen

La app móvil **cubre el flujo funcional** (acceso, cuentas, categorías, movimientos, estadísticas,
ajustes) y su arquitectura es sana: repositorios detrás de interfaces, importes exactos, pruebas.
Pero hoy es una **versión en pantalla pequeña de la web**, no una app móvil: navegación por
*drawer*, listas de texto plano y formularios en diálogos. Es lo más urgente porque es donde
registrarás gastos a diario.

Además, para llegar a las tiendas hay trabajo que no es de diseño (firma, icono, localización,
eliminación de cuenta, política de privacidad), y algunas decisiones dependen del **nombre**.

Los seis cambios de mayor impacto:

1. **Alta rápida de movimientos** (MN2, MM2): hoy son ~9 toques desde el Resumen; el objetivo
   es 4 o menos, con botón flotante y hoja inferior.
2. **Navegación** (MN1, MN3–MN5): barra inferior, rutas reales, un título por pantalla.
3. **Lista de movimientos** (MM1, MM3–MM5): agrupada por día, filas compactas, deslizar para
   anular con «Deshacer».
4. **Localización a español** (ML1): los selectores de fecha y hora salen en inglés.
5. **Resumen y Estadísticas con gráficas reales** (MD1, ME1) y comparación con el periodo anterior.
6. **Identidad visual y movimiento** (MV1–MV2): hoy es Material 3 sin personalizar y sin una
   sola animación propia.

## Cómo se hizo (y límites)

- Se compiló la app real para **navegador** con un arnés de captura (copia temporal de `lib/`,
  repositorios simulados en memoria, sin Supabase ni red) y se recorrió en un viewport de
  **390×844 a 2×** con Edge: login, registro, Resumen, menú lateral, Cuentas, Categorías,
  Movimientos (filtros, formulario), Estadísticas (selector de fecha), Configuración y tema oscuro.
  No se tocó tu emulador, tu sesión ni tus datos; no se copió tu configuración.
- Los datos son sintéticos y **iguales a los de la web** (4 cuentas, 99 movimientos).
- **Diferencias frente a un teléfono real**: no se evaluaron barras del sistema, teclado,
  gestos, retroalimentación háptica, escalado de fuente ni el botón Atrás. Esos puntos están
  marcados como *inferidos del código*. Conviene confirmarlos en el emulador en la fase de QA.
- Se leyó el código de las pantallas principales y la configuración de Android
  (`AndroidManifest.xml`, `build.gradle.kts`, `pubspec.yaml`, recursos).

## Lo que funciona y se debe conservar

- Arquitectura limpia: interfaces (`FinanceRepository`, `MovementRepository`…) que permiten
  sustituir datos sin tocar pantallas. Es lo que hizo posible esta auditoría y facilitará pruebas.
- Importes exactos con `BigInt`, `operationId` estable por intento (idempotencia), archivar en
  lugar de borrar, monedas sin mezclar.
- Sesión en almacenamiento seguro, `allowBackup=false` y un único permiso (`INTERNET`).
- Formulario de acceso correcto: autocompletado (`autofillHints`), validación, mostrar/ocultar
  contraseña, mensajes accesibles (`liveRegion`).
- Tema claro/oscuro/sistema persistido; teclado numérico con decimales en el importe;
  *pull-to-refresh* en listas; semántica de accesibilidad presente (el árbol se pudo recorrer).

## Hallazgos

Prioridad: **P1** bloquea el uso o la credibilidad · **P2** fricción importante · **P3** pulido.

### Navegación y estructura

![Acceso, Resumen y menú lateral](../../output/ux-audit/mobile/before/sheet1.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| MN1 | P1 | Navegación solo por *drawer* con 6 módulos: ningún destino queda a un toque y no hay barra inferior. Registrar un gasto desde el Resumen exige ~9 toques: menú → Movimientos → Nuevo → Cuenta (2) → Categoría (2) → Importe → Guardar. |
| MN2 | P1 | «Nuevo movimiento» es un botón dentro de la lista: desaparece al hacer scroll. No hay botón flotante ni acceso desde el Resumen. |
| MN3 | P2 | La barra superior dice siempre «Money Manager» (no la pantalla actual), incluye un botón de refrescar global que solo recarga los espacios (ya existe *pull-to-refresh*), y el nombre de la pantalla se repite en grande debajo: doble encabezado. |
| MN4 | P2 | El selector «Espacio financiero» ocupa ~80 px en todas las pantallas aunque haya un solo espacio. |
| MN5 | P2 | Los módulos se eligen con un entero (`_module` 0–5, orden no secuencial y con condicionales `!= null`), sin rutas. Consecuencias: sin enlaces profundos ni estado restaurado, el orden del menú pone Configuración antes de Estadísticas y, *por inferencia del código*, el botón Atrás de Android sale de la app en lugar de volver al Resumen. |
| MN6 | P3 | El menú lateral no muestra la identidad (nombre, correo) ni la versión. |

### Movimientos

![Cuentas, Categorías y Movimientos](../../output/ux-audit/mobile/before/sheet2.png)
![Formulario, filtros y Estadísticas](../../output/ux-audit/mobile/before/sheet3.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| MM1 | P1 | Cada registro es una tarjeta de texto plano de ~170 px (≈4 por pantalla): fecha cruda `2026-10-09 17:00`, el importe `-677.00 HNL` como una línea más (sin color ni jerarquía), la categoría sin su icono ni color (existen), sin agrupar por día y con 3 botones de texto («Cambios», «Corregir», «Anular») por registro. |
| MM2 | P1 | El alta es un `AlertDialog` con 3 desplegables, importe, nota (con contador `0/1000` visible) y una fecha que exige dos selectores encadenados (fecha y luego hora). No recuerda la última cuenta ni categoría, no hay atajos «Hoy/Ayer» y las categorías están en un desplegable en vez de una rejilla de iconos. |
| MM3 | P2 | Filtros apilados sin separación: las etiquetas «Tipo», «Cuenta» y «Categoría» quedan recortadas o pisadas por el campo anterior (visible en la captura). El mismo defecto aparece en Estadísticas («Cuenta», «Moneda»). |
| MM4 | P2 | Paginación con flechas (25 por página) y, antes de ver el primer movimiento, una tarjeta de totales y un texto explicativo. |
| MM5 | P2 | «Anular» pide confirmación pero no ofrece «Deshacer»; «Cambios» muestra las fechas con el formato crudo de `DateTime` (sin formatear). |

### Localización y formato

![Selector de fecha, ajustes y tema oscuro](../../output/ux-audit/mobile/before/sheet4.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| ML1 | P1 | La app no configura la localización de Material (`localizationsDelegates`, `supportedLocales`, `locale`). Resultado capturado: el selector de fecha dice «Select date», «Fri, May 1», «Cancel / OK» y las iniciales de la semana en inglés, y el tooltip del menú «Open navigation menu», con el idioma del equipo en español (es-HN). |
| ML2 | P2 | Fechas en ISO y cifras `-677.00 HNL` (moneda al final, signo `-`, sin símbolo) sin `intl`; el rango de Estadísticas se muestra como `2026-05-01` y con la zona horaria en texto. |

### Resumen y Estadísticas

| ID | P | Hallazgo |
| --- | --- | --- |
| MD1 | P1 | El Resumen son dos tarjetas de saldo y un contador de cuentas; un tercio de la pantalla queda vacío. Sin tendencia, gasto del mes ni últimos movimientos. |
| ME1 | P1 | Estadísticas es texto + `LinearProgressIndicator`: la evolución mensual por sí sola (6 meses × 2 barras) ocupa más de una pantalla de scroll. Ingreso y gasto usan `primary` y `tertiary` de Material 3 (tonos muy parecidos, con la pista casi invisible). Las fechas son `TextButton` que parecen texto («Desde: 2026-05-01») y hay 4 controles antes de ver contenido. |
| ME2 | P3 | Sin comparación con el periodo anterior ni atajos de periodo (este mes, 3 M, 6 M, año). |

### Cuentas, categorías y ajustes

| ID | P | Hallazgo |
| --- | --- | --- |
| MC1 | P2 | Todas las cuentas usan el mismo icono y no tienen color; la línea «Efectivo · Activa · Incluida en total» repite el tipo y es jerga («Activa» sobra). |
| MC2 | P2 | Categorías abre con dos desplegables de filtro apilados (Tipo y Estado) antes de la lista. |
| MS1 | P2 | Ajustes: los títulos de sección («Mi perfil», «Espacio financiero») se montan sobre la etiqueta del campo siguiente; se ven contadores de caracteres (`6/100`, `3/3`); zona horaria y moneda base son texto libre (los chips de zonas ayudan, pero no sustituyen a una lista). |

### Sistema visual, movimiento y mensajes

| ID | P | Hallazgo |
| --- | --- | --- |
| MV1 | P1 | Material 3 sin personalizar: `ColorScheme.fromSeed(#4F46E5)`, tipografía por defecto y un solo `InputDecorationTheme`. El primario sale apagado (botones grisáceos: «Ingresar» parece deshabilitado) y repite el índigo de la web. Aspecto de plantilla. |
| MV2 | P1 | Cero animaciones propias (ni `Animated*`, `Hero` ni transiciones de ruta), sin háptica, y las cargas son un `CircularProgressIndicator`, sin esqueletos. |
| MV3 | P2 | Mensajes técnicos al usuario: `WorkspaceShell` muestra `error.toString()` y la pantalla de arranque en *release* diría «Usa F5 … en VS Code» si faltara configuración. |
| MV4 | P3 | Login: título «Money Manager» en la barra sobre media pantalla vacía; sin «¿Olvidaste tu contraseña?»; el texto «Usa la misma cuenta que creaste en la web» deja de tener sentido si la app se publica sola. |

## Preparación para tiendas

Hoy no hay nada «roto», pero **ninguno de estos puntos está resuelto**. Los marcados con ⚠ dependen
del nombre o tienen plazos largos.

| Tema | Estado hoy | Acción |
| --- | --- | --- |
| ⚠ `applicationId` | `com.marvinjgarcia.money_manager` (con el `TODO` de la plantilla sin resolver). **No se puede cambiar tras publicar.** | Decidirlo junto con el nombre final, antes de la primera subida. |
| ⚠ Nombre visible | «Money Manager» es el nombre genérico de la app que reemplazas; probable choque en la tienda. | Nombre y logo antes de la ficha. |
| Icono | Icono de Flutter por defecto (verificado); sin icono adaptable ni monocromo. | Logo → icono adaptable + monocromo + pantalla de inicio. |
| Firma | La versión *release* se firma con claves de *debug* (`TODO` en `build.gradle.kts`). | Crear clave de subida y usar Play App Signing; `key.properties` y `*.jks` ya están en `.gitignore`. |
| Configuración de *release* | `dart-defines.local.json` está declarado como *asset*: viaja dentro de la app de producción (aunque `AppConfig.load()` solo lo lee en *debug*) y un clon limpio o CI no compila si falta. La URL de API por defecto es `http://10.0.2.2:3000`, solo válida en emulador. | Compilar *release* con `--dart-define-from-file`, quitar el *asset*, API en HTTPS (hito 9). |
| ⚠ Eliminación de cuenta | La API no tiene endpoint de borrado de cuenta (solo lo hacen las pruebas). | Google Play pide que las apps con registro permitan eliminar la cuenta y los datos **dentro de la app** y desde un **enlace web**. Añadir `DELETE /me` y pantalla en Ajustes (la API es ampliable). |
| ⚠ Prueba cerrada | — | Si tu cuenta de desarrollador es personal y nueva, Google exige una prueba cerrada con **al menos 12 testers durante 14 días seguidos** antes de producción (el recuento y la fecha de corte han cambiado; verifica en Play Console). Empieza pronto. |
| Política y fichas | No existen. | Política de privacidad pública, formulario de seguridad de los datos, clasificación de contenido, capturas, icono 512 y gráfico de funciones; comprobar en Play Console si aplica alguna declaración para apps financieras. |
| Permisos | Solo `INTERNET`; `allowBackup=false`. | Bien: simplifica la declaración de datos. |
| Nivel de API | Toma `flutter.targetSdkVersion`. | Confirmar que cumple el mínimo vigente de Play antes de subir. |
| iOS | No existe proyecto iOS. | Fuera de alcance por ahora; exige Mac y cuenta de Apple Developer. |

Fuentes: [requisitos de pruebas de Google Play](https://support.google.com/googleplay/android-developer/answer/14151465),
[Android Authority](https://androidauthority.com/google-play-app-testing-requirement-3510580).
Las reglas de eliminación de cuenta salen de resúmenes de terceros; **confirma el texto vigente
en la ayuda de Play Console** antes de preparar la ficha.

## Propuestas de diseño (móvil primero)

### Navegación

- **Barra inferior** (`NavigationBar` de Material 3) con **Inicio · Movimientos · Estadísticas · Más**
  y un **botón flotante «+»** siempre visible. «Más» agrupa Cuentas, Categorías y Ajustes; el
  perfil (nombre, correo, espacio, tema, cerrar sesión) vive en una hoja desde el avatar.
- **Rutas reales** con `go_router` y `StatefulShellRoute.indexedStack`: cada pestaña conserva su
  estado, el botón Atrás se comporta bien y se habilitan enlaces profundos (útiles también para
  un atajo de «Registrar gasto»).
- Barra superior con el **título de la pantalla actual** (sin duplicarlo) y sin botón de
  refrescar; el selector de espacio solo aparece si hay más de uno.

### Alta rápida (el cambio más valioso)

Hoja inferior a pantalla casi completa: control segmentado Gasto/Ingreso/Transferencia, **importe
grande** con el teclado numérico ya abierto, **rejilla de categorías** con icono y color,
**cuenta predeterminada = la última usada**, chips de fecha «Hoy · Ayer · Otra», nota plegada y
«Guardar y añadir otro». Objetivo: **registrar un gasto en 4 toques o menos** (botón «+» →
categoría → importe → guardar). Acceso extra: atajo de icono de la app («Registrar gasto»).

### Lista de movimientos

Agrupada por día («Hoy», «Ayer», fecha) con subtotal; fila compacta con círculo del color de la
categoría, título (nota o categoría), cuenta y **importe a la derecha con signo y color**
(cifras tabulares); deslizar para anular con *snackbar* «Deshacer»; búsqueda y filtros como
chips o en una hoja; carga continua al hacer scroll; esqueletos mientras carga.

### Resumen y Estadísticas

**Resumen**: saldo total como protagonista (selector de moneda), *sparkline* de 30 días, tarjeta
«Este mes» (ingresos, gastos, neto y variación), gráfica de gasto diario, donut de categorías,
últimos movimientos y cuentas en carrusel. Interruptor «ocultar saldos».
**Estadísticas**: control segmentado de periodo, barras agrupadas con línea de neto, donut por
categoría con *drill-down*, comparación con el periodo anterior, tooltips al tocar y animación
de entrada. Ingreso y gasto con colores semánticos distintos del color de marca.

### Identidad y movimiento

Esquema de color propio (no `fromSeed` por defecto) con `ThemeExtension` para los colores
semánticos, temas de componentes (botones, tarjetas planas con contorno, campos rellenos),
tipografía **empaquetada en la app** (sin descarga en tiempo de ejecución) con cifras tabulares,
y una capa de movimiento coherente: transiciones entre pestañas, entrada escalonada de listas,
cifras que cuentan, háptica al guardar y una celebración breve en hitos (primer movimiento,
importación). Respetar la opción del sistema para reducir animaciones.

## Librerías recomendadas (Flutter)

Contrastadas con búsquedas web el 2026-10-09; **confirma versión y mantenimiento al instalar**.

| Necesidad | Recomendación | Notas |
| --- | --- | --- |
| Navegación | **`go_router`** con `StatefulShellRoute` + `NavigationBar`. | Sustituye el entero `_module`. |
| Gráficas | **`fl_chart`**: líneas, barras, donut, dispersión y radar; documentación con tratamiento de animaciones. La versión más reciente que vi fue 1.2.0. | Alternativa: `syncfusion_flutter_charts` (más completa, pero con licencia comunitaria condicionada; evitar salvo necesidad). |
| Transiciones | **`animations`** (paquete oficial de Material motion: *container transform*, *shared axis*, *fade through*). | Para pestañas y apertura de detalles. |
| Efectos | **`flutter_animate`** (efectos encadenados sin controladores). Última versión que vi: nov. 2024; revisa su mantenimiento. | Alternativa: animaciones implícitas de Flutter (`TweenAnimationBuilder`, `AnimatedSwitcher`) para no sumar dependencias. |
| Ilustración animada | **Rive** o **Lottie** para celebraciones y estados vacíos. | Opcional, fase final. |
| Idioma y formato | **`flutter_localizations` + `intl`** (`es`, formato de moneda y fechas). | Resuelve ML1 y ML2. |
| Iconos | **Una sola familia en web y móvil.** Phosphor tiene variante para Vue y para Flutter (en Flutter, el fork `phosphor_icons` 3.x es compatible con tu SDK; el paquete original `phosphor_flutter` 2.1.0 puede no estar al día). | Revisa lo dicho en la auditoría web: mejor unificar que mezclar Lucide y Phosphor. |
| Tipografía | Fuente variable **incluida como *asset***; evitar la descarga en ejecución de `google_fonts`. | Resuelve tipografía y privacidad. |
| Atajos y seguridad | **`quick_actions`** (atajo «Registrar gasto»), **`local_auth`** (bloqueo biométrico opcional). | Útil en una app de dinero. |
| Sin conexión (decisión futura) | Cola de envío local sobre el `operationId` idempotente que ya existe, con `drift` (SQLite). | Hoy está fuera de alcance; ver decisiones. |

## Dependencias con backend (la API es ampliable)

Además de lo indicado en la auditoría web (comparación con el periodo anterior, granularidad
diaria, serie de saldo, últimos movimientos):

- **`DELETE /me`**: elimina la cuenta, sus espacios propios y datos asociados (definir qué pasa
  con espacios compartidos). Requisito de tienda (MT).
- **Búsqueda de movimientos** (`q=`) y **ordenación/paginación por cursor** para la carga continua.
- **«Última cuenta/categoría usada»** y **plantillas** de gasto frecuente (opcional; reduce más
  los toques de la alta rápida).

## Secuencia sugerida, móvil primero (insumo para el plan)

> Esta secuencia fue el borrador. **La vigente, con numeración 10.x y criterios de aceptación, es
> [redesign-plan.md](redesign-plan.md)** (ya refleja que tu respaldo real está importado).

| Fase | Contenido | Hallazgos |
| --- | --- | --- |
| 0. Arreglos rápidos | Localización a español, separar filtros y títulos de sección, formato de fechas y cifras con `intl`, ocultar el selector de espacio si hay uno, título por pantalla, quitar el botón de refrescar, mensajes de error legibles. | ML1, ML2, MM3, MN3, MN4, MS1, MV3 |
| 1. Fundación visual | Nombre e identidad, esquema de color y tipografía propios, `ThemeExtension`, temas de componentes, base de movimiento. | MV1, MV2 |
| 2. Estructura | `go_router`, barra inferior, botón flotante, hoja de perfil. | MN1, MN2, MN5, MN6 |
| 3. Alta rápida y lista | Hoja de alta rápida, lista agrupada, deslizar con «Deshacer», carga continua, filtros. | MM1, MM2, MM4, MM5 |
| 4. Resumen y estadísticas | `fl_chart`, comparación, ampliación de API. | MD1, ME1, ME2 |
| 5. Cuentas, categorías y ajustes | Iconos y colores, selector de color, listas de zona horaria y moneda, vacíos ilustrados, eliminación de cuenta. | MC1, MC2, MS1, MV4 |
| 6. Tienda | Icono y pantalla de inicio, firma, configuración de *release*, HTTPS, política de privacidad, ficha, **prueba cerrada de 14 días**. | tabla de tiendas |
| 7. Web | Reutiliza tokens y patrones: landing, acceso, navegación y estadísticas (ver [web-audit.md](web-audit.md)). | L*, A*, N*, D*, E* |

La **fase 6 tiene un plazo fijo** (la prueba cerrada): conviene tener una versión estable del
flujo de alta rápida antes de empezar a contarlo. El nombre debe estar decidido antes de la
fase 1 si quieres evitar rehacer iconos, `applicationId` y ficha.

## Decisiones abiertas

1. **Nombre y logo**: pasan de «después» a «antes de la fase 1» si el destino es una tienda.
2. **Funcionamiento sin conexión**: hoy fuera de alcance. Con registro en el punto de compra (a
   menudo sin señal) pasa a ser una función real de uso diario. La idempotencia por `operationId`
   ya permite una cola de envío segura. ¿Se incluye en este hito o en uno posterior?
3. **Bloqueo biométrico y «ocultar saldos»**: opcionales, recomendados en una app de dinero.
4. **Idiomas**: ¿solo español (es-419) o también inglés para la ficha?
