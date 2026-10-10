# Auditoría UX/UI de la web

Fecha: 2026-10-09 · Alcance: `apps/web` (landing, login, 7 módulos) · Estado: diagnóstico,
sin cambios de código. Los identificadores (L1, M3…) sirven para referenciar hallazgos
desde el plan de rediseño.

## Resumen

La web **funciona y es accesible en lo básico**, pero hoy es una interfaz de administración,
no un producto: la landing es una nota de estado del proyecto, el flujo principal
(registrar y revisar movimientos) es lento y verboso, las estadísticas no son gráficas
reales y no existe ningún movimiento ni animación. Visualmente todo comparte una sola
receta (tarjeta blanca grande, etiqueta en mayúsculas, H1, párrafo gris, índigo por
defecto), que es justo lo que da aspecto de plantilla.

Los cinco cambios de mayor impacto, en orden:

1. **Movimientos** (M1–M3): lista agrupada por día, fila compacta con icono de categoría, y
   registro en panel lateral (escritorio) o *bottom sheet* (móvil). Es la acción que más usarás.
2. **Navegación** (N1–N5): barra inferior en móvil (hoy el contenido empieza a 79 % de la
   pantalla), menú de usuario, y retirar la cabecera duplicada.
3. **Dashboard y Estadísticas** (D1, E1–E3): gráficas reales con librería, comparación con
   el periodo anterior y colores semánticos de ingreso/gasto.
4. **Landing** (L1–L2): reescribirla como página de producto, con visual animado y CTA.
5. **Sistema visual y movimiento** (V1–V3): fuente cargada, paleta propia, una capa de
   animación coherente que respete `prefers-reduced-motion`.

## Cómo se hizo (y límites)

- Se levantó la web local (Vite, `localhost:5173`) en **Edge** y se recorrieron las 9
  pantallas a 1440×900 y 390×844, en claro y oscuro: 24 capturas + 8 con formularios abiertos.
  En móvil se midieron 5 de los 7 módulos (el layout es el mismo en todos).
- Las capturas están en `output/ux-audit/web/before/` (no se versionan, ocupan unos 3 MB por
  ronda); se regeneran con `tools/ux-audit`. Auditoría de la app móvil: [mobile-audit.md](mobile-audit.md).
- **Datos sintéticos**: la API y Supabase se simularon en el navegador (4 cuentas, 8 categorías,
  99 movimientos en 6 meses). No hubo tráfico hacia tu Supabase ni tu API, y no se leyó `.env`.
  Los importes y saldos de las capturas son de ejemplo (el saldo negativo de «Efectivo» es un
  artefacto de los datos generados).
- Medido por script: desbordes horizontales, tamaño de objetivos táctiles, animaciones en
  ejecución y posición del primer `<h1>`. Los contrastes se calcularon con la fórmula WCAG
  sobre los tokens de `theme.css`.
- **No se evaluó**: navegación con teclado ni lector de pantalla, Safari/Firefox, rendimiento
  (Lighthouse), estados de error/vacío/carga lenta, ni los flujos de editar, anular y «Cambios».
  Conviene cubrirlos en la fase de QA.

## Lo que funciona y se debe conservar

- Contraste de texto AA en ambos temas (mínimo 5,4:1 en claro; 8,5:1 en el texto atenuado oscuro).
- Tokens semánticos en `theme.css`, modo oscuro sin parpadeo (script previo al primer pintado).
- Foco visible de 3 px, `aria-label` en botones de icono, `aria-hidden` en decorativos,
  `role="status"` / `role="alert"` en cargas y errores.
- Sin desbordes horizontales en ninguna de las 24 capturas; rutas por módulo con carga diferida.
- Reglas de dominio bien reflejadas en la UI: archivar en vez de borrar, importes exactos
  (`BigInt`), monedas sin mezclar, estados de error con «Reintentar».

## Hallazgos por pantalla

Prioridad: **P1** bloquea el uso o la credibilidad · **P2** fricción importante · **P3** pulido.

### Landing `/`

![Landing en escritorio](../../output/ux-audit/web/before/desktop-light-landing.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| L1 | P1 | El contenido es un estado de proyecto, no de producto: «Fundación técnica», lista del stack (Vue, NestJS, Flutter, PostgreSQL) y «el siguiente hito será definir el modelo financiero y la autenticación», que ya está obsoleto (`HomeView.vue`). |
| L2 | P1 | No hay propuesta de valor, imagen del producto ni llamada a la acción. «Ingresar» es solo un enlace de texto en la cabecera; ~35 % de la pantalla queda vacía a 1440×900. |
| L3 | P3 | El logo es solo texto y «Inicio» repite el enlace del logo. |

### Login y registro

![Login en escritorio](../../output/ux-audit/web/before/desktop-light-login.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| A1 | P1 | No hay «¿Olvidaste tu contraseña?»: ni `LoginView.vue` ni el store de auth contienen flujo de recuperación. Si olvidas la contraseña no hay salida. |
| A2 | P2 | Tarjeta de 760 px con formulario de 420 px: la mitad queda vacía y no hay contexto de marca ni de beneficio. |
| A3 | P3 | Estado «Procesando…» sin indicador visual; el cambio login/registro no tiene transición. |

### Estructura y navegación

| ID | P | Hallazgo |
| --- | --- | --- |
| N1 | P1 | **Móvil**: cabecera de 3 filas + menú de 2 columnas empujan el `<h1>` a y = 665 de 844 px en las 5 pantallas de módulo medidas (medido). En cada navegación hay que hacer scroll para ver el contenido. |
| N2 | P2 | Doble navegación: cabecera («Inicio», «Mi espacio») y lateral. Estando dentro, «Inicio» lleva a la landing de desarrollo. |
| N3 | P2 | Selector de tema = `<select>` nativo en la cabecera y repetido en Configuración › Apariencia. |
| N4 | P2 | Lateral con 7 ítems de igual peso; «Importar respaldo» (acción puntual) al mismo nivel que Movimientos; «Mi espacio / espacio financiero» es jerga del modelo de datos; el selector de espacio se muestra aunque haya uno solo; la leyenda «Espacio personal de trabajo» no informa; sin avatar ni nombre (el perfil ya tiene `display_name`). |
| N5 | P2 | La acción más frecuente (registrar un movimiento) no tiene acceso global: hay que entrar a Movimientos y abrir un formulario. |
| N6 | P3 | Objetivos táctiles por debajo de 44 px en la cabecera: «Inicio» 41×21, logo 145×24, selector de tema 85×38. |

### Resumen (dashboard)

![Dashboard en escritorio](../../output/ux-audit/web/before/desktop-light-dashboard.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| D1 | P1 | No responde «¿cómo voy este mes?»: solo saldos y un contador («Cuentas financieras: 4»). Sin gráfica, tendencia, gasto del mes ni últimos movimientos; el tercio inferior de la pantalla está vacío. |
| D2 | P2 | Los accesos son enlaces subrayados con color por defecto («Administrar cuentas →»); no hay botón primario «Registrar movimiento». |
| D3 | P3 | HNL y USD tienen el mismo peso; no hay total destacado ni desglose por cuenta. |

### Movimientos

![Movimientos con el formulario abierto](../../output/ux-audit/web/before/desktop-light-transactions-form.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| M1 | P1 | 25 tarjetas por página con 3 botones de texto cada una (75 botones). La página mide **~5 800 px** en escritorio y **~9 750 px** en móvil. Sin agrupar por día ni subtotales. |
| M2 | P1 | El importe es texto pequeño sin color ni jerarquía; la categoría (que ya tiene icono y color) no se muestra; el título «Gasto · Salud» mezcla tipo y categoría. |
| M3 | P1 | El registro (la acción principal) es un formulario en línea de 6 campos con `select` y `datetime-local` nativos. Empuja toda la lista, en escritorio ocupa una columna estrecha con media pantalla vacía y las acciones de la lista se atenúan. Sin pestañas Gasto/Ingreso/Transferencia, sin importe protagonista, sin rejilla de categorías, sin «guardar y añadir otro». |
| M4 | P2 | Fecha como «9/10/2026, 5:00:00 p. m.» (con segundos) por `toLocaleString`; sin «Hoy / Ayer». |
| M5 | P2 | Filtros: 5 controles + casilla + 2 botones; requieren pulsar «Filtrar»; fechas nativas `dd/mm/aaaa`. |
| M6 | P2 | `window.confirm` nativo para anular, archivar e importar (4 sitios): sin contexto visual ni «deshacer». |
| M7 | P3 | Paginación solo «Anterior/Siguiente»; mientras el formulario está abierto los botones de la lista quedan casi ilegibles. |

### Cuentas y categorías

![Formulario de categoría](../../output/ux-audit/web/before/desktop-light-categories-form.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| C1 | P2 | La tarjeta de cuenta repite el tipo («Efectivo» bajo «Efectivo»), sin color de cuenta; «Total incluido (activas y archivadas)» se repite por cada moneda. |
| C2 | P2 | Dos mecanismos distintos de filtrado en la misma pantalla: `select` de estado a ancho completo y chips Todas/Gastos/Ingresos. |
| C3 | P2 | Catálogo de solo **10 iconos**; color con `<input type="color">` nativo (barra gigante) sin paleta sugerida. |
| C4 | P3 | Editar/Archivar como botones de texto en cada fila. |

### Estadísticas

![Estadísticas en escritorio](../../output/ux-audit/web/before/desktop-light-statistics.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| E1 | P1 | No hay gráficas: son 12 barras de progreso (6 meses × ingreso/gasto) y barras por categoría hechas con `div`. Sin ejes, tooltips, interacción ni comparación con el periodo anterior; los meses se muestran como «2026-05». |
| E2 | P2 | Ingreso y gasto son índigo y morado: contraste entre sí **1,59:1**, solo se distinguen por la etiqueta. Convención financiera habitual: tonos claramente distintos y separados del color de marca. |
| E3 | P2 | Cuatro filtros + «Consultar» sin atajos de periodo (Este mes, 3 M, 6 M, Año); fechas nativas; texto «Período: 2026-05-01 — … Zona horaria: America/Tegucigalpa» (ISO y jerga). |
| E4 | P3 | «1 movimientos» (pluralización); KPIs sin variación frente al periodo anterior. |

### Importar respaldo y Configuración

![Configuración](../../output/ux-audit/web/before/desktop-light-settings.png)

| ID | P | Hallazgo |
| --- | --- | --- |
| I1 | P2 | `<input type="file">` nativo sin estilo ni arrastrar y soltar; texto técnico visible al usuario («No se guarda en Git ni en Storage»); botón deshabilitado casi ilegible (`opacity: .55`). |
| S1 | P2 | Zona horaria y moneda base son texto libre («Usa una zona IANA válida»): deberían ser lista con búsqueda. |
| S2 | P3 | «Apariencia» duplica el selector de tema de la cabecera. |

## Hallazgos transversales

| ID | P | Hallazgo |
| --- | --- | --- |
| V1 | P1 | **Sistema visual de una sola nota**: panel blanco grande con borde y sombra, tarjetas dentro de tarjetas, y el patrón etiqueta en mayúsculas + H1 + párrafo gris repetido en las 9 pantallas. Acento `#4F46E5` (el índigo por defecto de Tailwind) con morado secundario. |
| V2 | P2 | **Tipografía**: se declara `Inter` pero no se carga (sin `@font-face` ni paquete). Cada dispositivo usa su fuente del sistema (Segoe UI en Windows): la identidad cambia según el equipo. |
| V3 | P1 | **Cero movimiento**: ninguna `transition`, `@keyframes`, `animation` ni `prefers-reduced-motion` en el código, y 0 animaciones activas en las 24 capturas. Hover sin transición, cambios de ruta en seco, cargas como texto «Cargando…» sin *skeleton*, sin retroalimentación animada al guardar. |
| V4 | P2 | **Iconografía**: Lucide solo en menú y botones; estados vacíos solo con texto, sin ilustración. |
| V5 | P2 | **Accesibilidad fina** (cálculo WCAG): borde de campo **2,82:1** en claro (mínimo 3:1 para componentes de UI, 1.4.11); barra de gasto sobre su pista 2,93:1; texto blanco sobre botón primario en oscuro **4,47:1** (mínimo 4,5:1). |
| V6 | P3 | **Cifras**: `127,409.00 HNL` con la moneda como sufijo y sin símbolo; usar `Intl.NumberFormat` con `style: 'currency'`, numerales tabulares y alinear a la derecha. |
| V7 | P3 | `main.css` es un único archivo global de 638 líneas con clases por componente; conviene partirlo (estilos con ámbito) al migrar a un sistema de componentes. |

## Referencias: qué tomar y qué no

Las cuatro marcas que mencionas tiran en direcciones distintas; copiarlas todas a la vez
produce una mezcla incoherente. Propongo tomar **principios**, no assets (sus tipografías,
mascotas e ilustraciones son propiedad de cada marca).

| Referencia | Tomar | Evitar |
| --- | --- | --- |
| **Airbnb** | Calidez y espacio en blanco, un solo color de acento, tipografía grande, barra de categorías con iconos, radios generosos, jerarquía clara. Base del layout. | Fotografía como protagonista (aquí no hay fotos); copiar su coral. |
| **Phantom** | El patrón más cercano a tu caso: saldo enorme como protagonista, lista de activos/cuentas con su variación, tema oscuro cuidado, microinteracciones suaves. Base del dashboard y del modo oscuro. | Degradados morados saturados y brillos (se ve genérico y es «el look IA»). |
| **Duolingo** | Momentos de deleite acotados: celebrar el primer movimiento, una meta, la importación; botones táctiles que se «hunden»; ilustración con personalidad. | Aplicarlo a todo: una app de dinero totalmente «chunky» puede sentirse infantil. Mascota solo si llega a ser identidad propia. |
| **Meta** | Tono claro y cercano, titulares grandes y mucho aire. Referencia para el texto y el ritmo de la landing. | Su azul y su infinito (marca ajena). |

**Resultado sugerido**: estructura Airbnb, patrones de datos Phantom, deleite puntual Duolingo,
tono de landing Meta, con paleta y tipografía propias. Es compatible con las direcciones A/B/C
propuestas antes; esta combinación se parece más a una «A/B con momentos de C».

## Librerías recomendadas

Contrastadas con búsquedas web el 2026-10-09 (algunas fuentes no coinciden en el número de
versión): **confirma versión y licencia al instalar**. No medí el peso de los *bundles*; usa
`rollup-plugin-visualizer` antes de decidir.

| Necesidad | Recomendación | Alternativa | Notas |
| --- | --- | --- | --- |
| **Gráficas** | **Apache ECharts + `vue-echarts`**. El wrapper oficial (serie 8.x, ECharts 6) admite importación por módulos con *tree-shaking*. Cubre barras agrupadas, líneas/áreas, donut, mapa de calor de calendario, treemap y Sankey, con animación de entrada y tooltips integrados. | **Unovis** (`@unovis/vue`): es la base de los gráficos de shadcn-vue; aspecto más sobrio y API declarativa. **Chart.js + `vue-chartjs`**: lo más sencillo si solo necesitas barras y donut. | ECharts es el más completo para el futuro (flujo de caja, calendario). Importa solo los módulos usados. |
| **Animación de interfaz** | **Motion for Vue (`motion-v`)**: licencia MIT; muelles, animaciones de layout, gestos, scroll y `AnimatePresence`. | `<Transition>` / `<TransitionGroup>` de Vue para listas simples; **View Transitions API** para cambios de ruta como mejora progresiva. | Los números de versión de las fuentes no coinciden: confirma `latest` en npm. |
| **Animación de landing** | **GSAP + ScrollTrigger** para la narrativa por scroll. GSAP pasó a ser gratuito, incluidos los *plugins* y el uso comercial, tras la adquisición por Webflow. | CSS *scroll-driven animations* (verifica soporte en caniuse). | Úsalo solo en la landing; en la app basta Motion. |
| **Ilustración animada** | **Rive** o **dotLottie** para celebraciones y estados vacíos. | SVG + Motion. | Opcional, fase final. |
| **Componentes accesibles** | **Reka UI** (antes Radix Vue): primitivos sin estilo y accesibles para menú desplegable, diálogo, popover, pestañas, *select*, *combobox*, calendario y selector de fechas, toast. Estilos con tus propios tokens. | **shadcn-vue** (Reka UI + Tailwind): rápido, pero es el origen del aspecto «hecho con IA» que quieres evitar. | Reka UI cubre M3/M5/M6/S1 sin imponer estética. |
| **Iconos** | Elegir **una sola familia para web y móvil**. **Phosphor** (varios pesos, incluido *duotone*, más cálido) tiene variante para Vue y para Flutter. | Mantener **Lucide** en la web (confirmar equivalente en Flutter) o **Iconify** para acceder a muchos sets. | Ampliar el catálogo de categorías de 10 a ~60–100 iconos. Ver [mobile-audit.md](mobile-audit.md). |
| **Tipografía** | Fuente variable autoalojada con `@fontsource-variable/*`; numerales tabulares (`font-variant-numeric: tabular-nums`) en cifras. Candidatas gratuitas: Plus Jakarta Sans, DM Sans, Figtree, o Fontshare (General Sans, Satoshi). | — | Resuelve V2 y V6. |
| **Utilidades** | **VueUse**: `useTransition` (cifras que cuentan hacia arriba), `useIntersectionObserver` (revelar al hacer scroll). | — | Ya compatible con Vue 3. |

Preferencia: **no añadir Tailwind** salvo que quieras otro flujo de trabajo; los tokens CSS
actuales + Reka UI son suficientes y mantienen el control del aspecto.

Fuentes: [vue-echarts](https://github.com/ecomfe/vue-echarts) · [Motion for Vue](https://github.com/motiondivision/motion-vue) ·
[GSAP gratuito](https://webflow.com/blog/gsap-becomes-free) · [Reka UI](https://reka-ui.com) ·
[Unovis y shadcn-vue charts](https://www.shadcn-vue.com/docs/components/chart).

## Propuestas de diseño

### Landing

Estructura de una página, honesta (sin métricas ni testimonios inventados):

1. **Hero**: titular + subtítulo + CTA principal «Entrar» y secundario «Ver cómo funciona»,
   con una maqueta animada del dashboard (saldo que cuenta hacia arriba, gráfica que se dibuja).
2. **Tira de hechos**: «Web y Android», «Tus datos son tuyos», «Importa tu historial».
3. **Tres beneficios** con visual propio: registrar en 3 toques, ver a dónde va tu dinero,
   varias monedas sin mezclarlas.
4. **Cómo funciona** en 3 pasos, con progreso ligado al scroll.
5. **Importar tu respaldo**: el diferenciador (traer tu historial de Money Manager).
6. **Privacidad y seguridad**, en lenguaje de usuario.
7. **CTA final** y pie.

Animación: entrada escalonada del hero, cifras que cuentan, trazado de la gráfica, aparición
por scroll, cabecera transparente que se vuelve sólida, botón con respuesta al pulsar.
Todo con alternativa para `prefers-reduced-motion`.
*Si la app seguirá siendo solo para ti*, basta una versión corta (hero + 3 beneficios + CTA).

### Menús y navegación

- **Escritorio**: lateral compacto y colapsable (iconos + tooltips) con dos grupos —
  *Diario* (Resumen, Movimientos, Estadísticas) y *Gestionar* (Cuentas, Categorías) —;
  «Importar» pasa a Configuración; botón primario fijo «+ Nuevo movimiento»; menú de usuario
  (avatar y nombre) con Tema, Configuración y Cerrar sesión; selector de espacio solo si hay
  más de uno; paleta de comandos `Ctrl/Cmd + K`. El indicador activo se desliza entre ítems.
- **Móvil**: barra inferior con 4 destinos + «Más» y botón central «+»; cabecera mínima
  (título y avatar); desaparece el lateral. Resuelve N1.

### Dashboard

Saldo total como protagonista (selector de moneda como control segmentado) con *sparkline* de
30 días; fila «Este mes» con ingresos, gastos y neto con variación frente al mes anterior;
gráfica de gasto diario o área de saldo; donut con las categorías principales; «Últimos
movimientos» (5–7) con icono de categoría; cuentas como chips con su saldo; acción
«+ Registrar» siempre visible.

### Estadísticas

Control segmentado de periodo (este mes, 3 M, 6 M, año, personalizado), aplicado al cambiar;
barras agrupadas ingreso/gasto con línea de neto; donut o treemap por categoría con *drill-down*
a los movimientos; comparación con el periodo anterior; mapa de calor de gasto diario;
tooltips, leyenda interactiva, animación de entrada y estados vacíos ilustrados.
Colores semánticos (ingreso/gasto) separados del color de marca y con etiqueta o patrón,
no solo color.

### Movimientos

Lista agrupada por día («Hoy», «Ayer», fecha) con subtotal; fila compacta: icono de
categoría en círculo de su color, título (nota o categoría), cuenta, importe a la derecha
con signo y color; acciones en menú «⋯» (en móvil, deslizar); búsqueda y filtros como chips o
panel; registro en panel lateral (escritorio) o *bottom sheet* (móvil) con pestañas de tipo,
importe grande con teclado numérico, rejilla de categorías, fecha «Hoy/Ayer/Elegir» y
«guardar y añadir otro»; *toast* con «Deshacer» tras anular; *skeletons* de carga.

## Dependencias con backend

`GET /statistics` hoy devuelve totales, serie mensual y categorías. Para el diseño propuesto
hace falta ampliar el contrato (ver `docs/statistics-settings.md`):

- Comparación con el periodo anterior (parámetro o segunda consulta).
- Granularidad `day | week | month` para gasto diario y el mapa de calor.
- Serie de saldo en el tiempo por cuenta/moneda.
- Últimos movimientos para el Resumen (ya existe el listado; basta con `limit`).

`docs/plan.md` exige acuerdo expreso del usuario para ampliar el alcance; este rediseño debería
registrarse como un hito nuevo, con las ampliaciones de API como subtareas separadas.

## Secuencia sugerida (insumo para el plan)

Con el orden acordado (móvil primero), estas fases web siguen a las de la app móvil y
reutilizan sus tokens y patrones. **La secuencia vigente es la subfase 10.8 de
[redesign-plan.md](redesign-plan.md)**; esta tabla es el borrador.

| Fase | Contenido | Hallazgos |
| --- | --- | --- |
| 0. Fundación | Paleta y tipografía propias, tokens compartidos con Flutter, fuente cargada, formateadores de cifras y fechas, base de primitivos (Reka UI) y de movimiento. | V1, V2, V5, V6, V7 |
| 1. Estructura | Navegación nueva (lateral + barra inferior + menú de usuario), cabecera unificada, tema. | N1–N6, S2 |
| 2. Movimientos | Lista agrupada, panel/sheet de registro, filtros, confirmaciones propias, *toasts*. | M1–M7 |
| 3. Dashboard y estadísticas | Gráficas, comparación, ampliaciones de API. | D1–D3, E1–E4 |
| 4. Landing y acceso | Landing nueva, login/registro, recuperación de contraseña. | L1–L3, A1–A3 |
| 5. Resto y pulido | Cuentas, categorías (más iconos, selector de color), importar, configuración, estados vacíos, animaciones finales. | C1–C4, I1, S1, V3, V4 |
| 6. QA | Teclado, lector de pantalla, Safari/Firefox, Lighthouse, datos reales. | — |

Cada fase debería cerrar con capturas antes/después con el mismo conjunto de datos de esta
auditoría y con `npm run check`. `tools/ux-audit` (README incluido) reproduce las capturas.

## Decisiones

**Resueltas (2026-10-09)**

- Uso: personal al principio, con posible publicación en tiendas. La landing será corta
  (hero, tres beneficios, CTA), pero con política de privacidad, eliminación de cuenta y
  nombre definitivo antes de publicar. Detalle en [mobile-audit.md](mobile-audit.md).
- Orden: **móvil primero**, con tokens y patrones compartidos con la web.
- La API de estadísticas y cuenta **se puede ampliar** dentro de este rediseño.
- Las capturas **no se versionan**; se regeneran con `tools/ux-audit`.

**Abiertas**

1. Dirección visual (A/B/C) y tablero de referencias.
2. Nombre y logo: pasan a ser previos a la fase de identidad si el destino es una tienda.
