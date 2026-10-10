# Flutter: base funcional y catálogos

## Módulos y límites

- `lib/main.dart`: configuración e inicialización. No concentra las pantallas.
- `lib/app.dart`: tema y puerta de sesión.
- `lib/core/auth`: SDK Supabase, renovación del token y persistencia de sesión
  mediante flutter_secure_storage. El cierre de sesión usa scope local, sin
  cerrar las sesiones de la web.
- `lib/core/api`: HTTP con bearer token, tiempo máximo y errores sin detalles
  privados. Las finanzas se leen exclusivamente mediante la API NestJS.
- `lib/core/theme`: tema índigo Claro/Oscuro/Sistema; preferencia local.
- `lib/core/format.dart`: formatos de fecha en español (`intl`); ninguna pantalla muestra fechas ISO.
  La app fija la localización en español (`es`) y usa los delegados de Material, de modo que
  selectores de fecha, tooltips y botones del sistema salen en español.
- `lib/features/auth`: ingreso con correo/contraseña y botón de ojo.
- `lib/features/workspaces`: modelos, repositorio y contenedor principal (`WorkspaceShell`). Barra
  inferior (`core/widgets/pisto_nav_bar.dart`) con Inicio, Movimientos, Estadísticas y Más, y botón
  flotante «+» para registrar un movimiento. «Más» abre Cuentas, Categorías y Configuración a
  pantalla completa. La hoja de cuenta (avatar) ofrece espacio (si hay varios), tema y cerrar
  sesión. Atrás vuelve a Inicio desde cualquier pestaña. Las pestañas se reconstruyen al abrirse y
  al tocar la activa, para no mostrar datos desactualizados. «+» abre la hoja de alta rápida
  (`features/movements/quick_add_sheet.dart`); la última cuenta usada por espacio se recuerda con
  `core/usage_store.dart` (`SharedPreferencesAsync`, solo un identificador, nunca importes).
- `lib/features/summary`: saldos incluidos por moneda y cantidad de cuentas.
- `lib/features/accounts`: alta, consulta, edición, archivado/restauración y formulario.
- `lib/features/categories`: catálogo ingreso/gasto, iconos, colores, formularios y
  archivado/restauración, con filtros por estado y tipo.
- `lib/features/settings`: apariencia. Perfil/espacio completos se portarán después.

El cambio de espacio o usuario desmonta la vista anterior. No se guardan
movimientos ni saldos en el dispositivo ni se usa una clave administrativa.
Los importes se procesan con BigInt; archivar una cuenta no elimina su saldo.
La sesión persistida y el tema son locales a cada instalación. No es modo offline.

## CRUD de cuentas y categorías

La app utiliza los endpoints existentes POST/PATCH de la API y solicita las listas
con `status=all`. Los filtros Activas/Archivadas/Todas no alteran la información
histórica. Owner/admin/member pueden escribir; viewer y roles desconocidos no
tienen controles de escritura. La API y PostgreSQL siguen validando los permisos.

La moneda y saldo inicial de las cuentas solo se establecen al crearlas. Editar
envía nombre, tipo e inclusión en el total, nunca sobrescribe saldos. El saldo
inicial acepta signos, punto/coma decimal y hasta dos decimales, sin separadores
de miles; se convierte a unidades menores con BigInt y se verifica el límite.
Las categorías mantienen su tipo ingreso/gasto al editar y reutilizan las diez
claves de iconos de la web/API con iconos Material equivalentes.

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

Movimientos está separado en repositorio/contratos, alta rápida (hoja inferior),
formulario de corrección y pantalla de historial. La lista agrupa por día
(`movement_groups.dart`) con neto diario por moneda, muestra cada fila con
`CategoryDot` + importe con signo (`movement_row.dart`, `core/money_format.dart`) y abre
el detalle en una hoja. Las categorías del alta se ordenan por uso reciente a partir de
los últimos 100 movimientos; el buscador de categorías es local. Consume los endpoints compartidos de gastos, ingresos, transferencias,
correcciones, anulación e historial de revisiones. Incluye filtros por tipo,
cuenta, categoría, rango de fechas y anulados, paginación de 25 registros y
totales exactos por moneda. Las fechas del formulario/filtros usan la zona local
del dispositivo y se envían en UTC; Hasta incluye todo el día seleccionado.
El formulario solo ofrece recursos activos y transferencias de la misma moneda;
la creación conserva UUID y payload al reintentar respuestas inciertas.
La corrección conserva el tipo, el saldo inicial no se modifica desde este módulo
y viewer solo puede consultar. El cierre/caducidad de sesión elimina sus diálogos.

Estadísticas tiene repositorio, pantalla de filtros y visualización separados:
totales/neto por moneda, barras mensuales y distribución por categoría con
porcentajes. Importes BigInt; solo las proporciones gráficas acotadas se convierten
a double. Fechas civiles inclusivas, cuenta (también archivada) y moneda; la API
utiliza la zona horaria del perfil. El reporte anterior se oculta al modificar
filtros/cargar y las respuestas de espacios abandonados se ignoran. Acceso viewer.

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
