# Plan de rediseño: identidad, móvil primero y publicación

Fecha: 2026-10-09 · Estado: redactado, pendiente de iniciar la fase 10.0 ·
Decisión de origen: [ADR 0003](../decisions/0003-redesign-direction.md) ·
Diagnóstico: [web](web-audit.md) y [móvil](mobile-audit.md) (los IDs como MN1 o D1 salen de ahí).

Este documento detalla los hitos **10** (identidad y rediseño) y **11** (publicación en Google
Play) de `docs/plan.md`. Los tamaños (S, M, L) son orientativos y se revisan al terminar
cada fase: S ≈ un día de trabajo, M ≈ de dos a cuatro días, L ≈ una o dos semanas.

## 1. Objetivo

Que registrar un gasto tome 4 toques o menos, que Inicio y Estadísticas respondan «¿cómo voy?»
con gráficas reales, que la app tenga identidad propia y movimiento cuidado, y que pueda
publicarse en Google Play sin retrabajo. La web adopta después los mismos tokens y patrones.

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
| 10.1 | Identidad y fundación visual (**puerta: nombre**) | M | 10.0 | MV1, V1, V2, V5, V6 |
| 10.2 | Arreglos rápidos y localización | S | 10.0 | ML1, ML2, MM3, MN3, MN4, MS1, MV3 |
| 10.3 | Navegación y estructura | M | 10.1 (tokens), 10.2 | MN1, MN2, MN5, MN6 |
| 10.4 | Alta rápida y lista de movimientos | L | 10.3 | MM1, MM2, MM4, MM5 |
| 10.5 | Inicio y Estadísticas con gráficas (+ API) | L | 10.4 | MD1, ME1, ME2 |
| 10.6 | Cuentas, categorías, ajustes, vacíos y eliminación de cuenta (+ API) | M | 10.4 | MC1, MC2, MS1, MV4 |
| 10.7 | Movimiento y pulido | M | 10.5, 10.6 | MV2 |
| 10.8 | Web (a–e) | L | 10.1 en adelante | L*, A*, N*, D*, M*, C*, E*, I*, S*, V* |
| 11 | Publicación en Google Play | M + 14 días | hito 9, 10.4, 10.6, ADR 0004 | tabla de tiendas |

**Ruta crítica**: 10.0 → 10.1 (nombre) → 10.3 → 10.4 → *hito 9 (API en HTTPS)* → prueba cerrada
de 14 días. El resto (10.5–10.8) puede avanzar **durante** esos 14 días, subiendo nuevas
versiones a la prueba. Por eso conviene reclutar a los testers pronto y no esperar a terminar
el rediseño.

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

### 10.1 Identidad y fundación visual — M (puerta: nombre)

- **Nombre**: lista corta de 3–5 con criterios (corto, pronunciable en español e inglés, sin
  choque con apps existentes, dominio y usuario disponibles, búsqueda de marca básica).
  «Money Manager» queda descartado como marca (es el nombre de la app que reemplazas).
  Decisión en el **ADR 0004**: nombre, etiqueta visible y `applicationId` (**permanente** tras
  publicar; hoy `com.marvinjgarcia.money_manager`).
- **Logo**: marca vectorial (SVG) en color, monocromo y sobre oscuro; icono adaptable de
  Android (capas y versión monocromática), favicon y 512 px de ficha. Legible a 16 px.
- **Paleta** clara/oscura: neutros cálidos, un acento de marca que **no** sea índigo ni violeta,
  ingreso, gasto, aviso e información como colores semánticos, y al menos seis series de
  gráficos distinguibles.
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
- [ ] ADR 0004 con nombre, `applicationId`, etiqueta y comprobaciones de disponibilidad.
- [ ] El script de contraste pasa en ambos temas (texto 4,5:1; componentes y series 3:1).
- [ ] Web y móvil compilan con los tokens generados; no queda ningún literal del índigo anterior.
- [ ] Capturas `after-10.1`: cambian color y tipografía, no la estructura.
- [ ] Las secciones de tema de `web-architecture.md` y `mobile-architecture.md` actualizadas.

*Si el nombre se retrasa*: 10.2 y 10.3 no dependen de él y pueden avanzar; solo el logo, los
iconos de la app y el `applicationId` esperan.

### 10.2 Arreglos rápidos y localización (móvil) — S

- Localización a español: `flutter_localizations`, `locale` y `supportedLocales` (ML1).
- Formato con `intl`: fechas legibles («9 oct 2026», «Hoy», «Ayer»), moneda con símbolo y signo
  correcto, sin ISO en pantalla (ML2). Centralizar en un módulo con pruebas.
- Filtros y títulos de sección con separación correcta (MM3, MS1); sin contadores de caracteres.
- Título por pantalla, sin refrescar global y sin selector de espacio si hay uno solo (MN3, MN4).
- Errores legibles en lugar de `error.toString()` y pantalla de arranque sin «F5 / VS Code» en
  *release* (MV3).

**Aceptación**
- [ ] Prueba de widget con `locale: es`: el selector de fecha y los tooltips salen en español.
- [ ] Capturas `after-10.2` sin etiquetas recortadas; `flutter analyze` y `flutter test` verdes.

### 10.3 Navegación y estructura (móvil) — M

- `go_router` con `StatefulShellRoute.indexedStack` en lugar del entero `_module`.
- `NavigationBar`: **Inicio · Movimientos · Estadísticas · Más**, con botón flotante «+»
  (el destino «Más» agrupa Cuentas, Categorías y Ajustes).
- Hoja de perfil desde el avatar: nombre, correo, espacio (si hay más de uno), tema, versión y
  cerrar sesión.
- Se conservan las invariantes existentes: el cambio de espacio o de usuario desmonta la vista
  anterior y sus diálogos privados.

**Aceptación**
- [ ] El botón Atrás vuelve a Inicio desde cualquier pestaña y solo sale desde Inicio (emulador).
- [ ] Cada pestaña conserva su estado al cambiar; ningún módulo principal requiere más de un toque.
- [ ] Pruebas de widget de rutas y de limpieza al cerrar sesión; capturas `after-10.3`.

### 10.4 Alta rápida y lista de movimientos — L

**Alta (hoja inferior)**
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
- [ ] Del Inicio a un gasto guardado en **≤ 4 interacciones** con cuenta y tipo predeterminados
  (prueba de integración con repositorios simulados).
- [ ] Reintento tras respuesta incierta no duplica (prueba existente adaptada).
- [ ] Deshacer restaura saldos exactos (API e2e + SQL); viewer no puede escribir.
- [ ] Con el perfil escala real, la lista carga por páginas y el selector de categorías es usable.
- [ ] Fuente al 200 % sin desbordes; TalkBack lee hoja y filas; capturas `after-10.4`.

### 10.5 Inicio y Estadísticas con gráficas (móvil + API) — L

**API**: `GET .../statistics` con `granularity=day|week|month` (límite de puntos documentado),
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

- **Cuentas**: icono y color por tipo; **clasificación guiada de las 7 importadas** (hoy «Otra»).
- **Categorías**: catálogo de ~60–100 iconos, paleta de color y **asignación guiada para las 47
  importadas** (sugerencia por nombre; hoy todas «General»).
- **Ajustes**: zona horaria y moneda con lista y búsqueda.
- **Vacíos y primera ejecución**: estados con ilustración y guía «crea tu primera cuenta».
- **Acceso**: «¿Olvidaste tu contraseña?» (restablecimiento de Supabase) y texto sin referencias
  a la web.
- **Eliminar cuenta** en Ajustes, con confirmación explícita.

**API y base de datos**
- Catálogo de iconos: el DTO sigue siendo la lista permitida; la comprobación SQL actual
  (`IN (...)` de diez valores) pasa a validar solo el formato de identificador (sin URLs ni
  SVG). Los clientes usan un icono seguro por defecto si no conocen el identificador.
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

- Transiciones entre pestañas y detalles con `animations`; entrada escalonada de listas; cifras
  que cuentan en Inicio; háptica al guardar y anular; celebración breve en hitos (primer
  movimiento); esqueletos; atajo de icono «Registrar gasto» (`quick_actions`).
- Revisión de modo oscuro, fuente al 200 %, tono de los textos y rendimiento en modo *profile*.

**Aceptación**
- [ ] Ninguna animación ignora «reducir animaciones».
- [ ] Sin picos sostenidos de más de 16 ms al desplazar la lista y abrir la hoja (registro de
  DevTools; en teléfono físico si hay uno).
- [ ] Contraste del modo oscuro validado; capturas `after-10.7`.

### 10.8 Web — L

Adopta los tokens y patrones ya probados en móvil. Subfases independientes:

| Subfase | Contenido | Hallazgos |
| --- | --- | --- |
| a. Estructura | Lateral colapsable agrupado, menú de usuario, selector de espacio condicional, `Ctrl/Cmd + K`, componentes accesibles (Reka UI). | N1–N6 |
| b. Movimientos | Lista agrupada, panel lateral de alta, filtros, diálogos propios en lugar de `window.confirm`, avisos con «Deshacer». | M1–M7 |
| c. Resumen y Estadísticas | Gráficas ECharts importadas por módulos, mismos contratos de API. | D1–D3, E1–E4 |
| d. Landing y acceso | Landing corta (hero con maqueta animada, tres beneficios, CTA), login con recuperación de contraseña, **páginas públicas `/privacidad` y `/eliminar-cuenta`** (las exige el hito 11). | L1–L3, A1–A3 |
| e. Resto | Cuentas, categorías, importar (selector y arrastrar), configuración, estados vacíos. | C1–C4, I1, S1–S2, V* |

**Aceptación común**
- [ ] Presupuesto de peso fijado tras medir con el visualizador y respetado.
- [ ] Recorrido completo con teclado y `prefers-reduced-motion` respetado.
- [ ] Capturas `after-10.8*`; `npm run check` verde; `web-architecture.md` actualizado.

## 6. Hito 11: publicación en Google Play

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
| Búsqueda de movimientos | 10.4 | `q` sobre nota, categoría y cuenta. |
| Restaurar movimiento anulado | 10.4 | `POST .../transactions/:id/restore`; revisión «restore»; saldos recalculados. |
| Uso de categorías | 10.4 | `GET .../categories/usage?days=90` (frecuentes). |
| Granularidad y comparación | 10.5 | `granularity`, `compare=previous` en estadísticas. |
| Serie de saldo | 10.5 | `GET .../balance-series`. |
| Catálogo de iconos | 10.6 | Lista permitida en el DTO; SQL valida solo el formato. |
| Eliminar cuenta | 10.6 | `DELETE /me` con función `SECURITY DEFINER` acotada. |

Cada cambio incluye migración nueva (versión mayor que `20261009000700`), pruebas SQL/RLS,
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

1. **Nombre y logo** (puerta de 10.1; ADR 0004).
2. **Color de marca** concreto (dos propuestas en 10.1).
3. **Familia de iconos** (resultado del mini-estudio de 10.1).
4. **Tipo de cuenta de desarrollador de Play** (11.0).
5. **Reporte de fallos** y qué declarar (11.5).
