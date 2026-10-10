# Plan de trabajo

## Alcance y reglas

Vue para web, Flutter para Android y NestJS/Fastify como API compartida. Supabase
alojado para PostgreSQL y autenticación; no modificar la sesión de Tally ni exigir Docker.
Diseño multiusuario con espacios financieros, RLS y roles. Nunca versionar secretos,
respaldos reales ni datos personales. El respaldo `.mmbackup` guía el adaptador de
importación, no el modelo canónico. Las escrituras financieras deben ser atómicas;
importes en unidades menores exactas y saldos derivados de movimientos.

## Alcance del MVP acordado

El MVP abarca backend y web con el flujo completo de los CRUD de Cuentas,
Categorías y Movimientos, y termina con la importación del respaldo personal
`.mmbackup` de la aplicación anterior. Resumen, autenticación, aislamiento por usuario,
menú modular y tema índigo son la base compartida de estos flujos.

- Cuentas y categorías: crear, consultar, editar y retirar del uso mediante archivado
  seguro, conservando las referencias del historial. El archivado está implementado.
- Movimientos: crear, consultar, corregir y anular; la anulación sustituye el borrado
  destructivo para conservar trazabilidad y recalcular saldos.
- Importación: vista previa, mapeo al modelo propio, validación, confirmación antes de
  escribir, conciliación de saldos y prevención de duplicados. No versionar ni publicar
  el archivo personal; no copiar la base de datos de la otra aplicación.

El cierre del MVP requiere poder importar la información existente y continuar
administrándola desde los módulos. Las limitaciones actuales de edición de moneda,
tipo de movimiento y saldo inicial siguen explícitas hasta definir ajustes seguros.

Flutter, despliegue, pruebas en producción, presupuestos, recurrencias, adjuntos,
conversión de divisas, offline, exportación/restauración propia y administración avanzada
de usuarios quedan para etapas posteriores. No ampliar el MVP sin acuerdo del usuario.

## Hitos y aceptación

| Hito | Estado | Criterios de aceptación |
| --- | --- | --- |
| 1. Base técnica y Supabase | Implementado | Monorepo, entornos ignorados, conexión TLS y migraciones versionadas; pruebas de aislamiento. |
| 2. Autenticación web | Implementado; usuario ya registrado | Registro, confirmación de contraseña, login/logout, rutas privadas y token verificado en API. |
| 3. Cuentas financieras | Implementado; prueba de uso pendiente | Crear/listar/editar, saldo inicial atómico, reintentos sin duplicados y totales por moneda; viewer no escribe. |
| 4. Categorías | Implementado; prueba de uso pendiente | Crear/listar/editar ingresos y gastos con color/icono, tipo inmutable y aislamiento por espacio. |
| 5. Movimientos | Implementado; prueba personal pendiente | Ingresos, gastos y transferencias atómicas; correcciones y anulaciones auditadas; saldos exactos e idempotencia. |
| 6. Historial y resumen | Implementado; prueba personal pendiente | Paginación, filtros por fecha/cuenta/categoría/tipo, anulados opcionales y resumen por moneda. |
| 7. Importación del respaldo | Implementado; confirmación personal pendiente | Vista previa, espacio nuevo, mapeo canónico, validación, conciliación y reintentos sin duplicados. |
| 8. Flutter funcional | Autenticación, espacios, resumen y CRUD de cuentas/categorías implementados | Completar movimientos, estadísticas/configuración y verificar en Android contra la misma API. |
| 9. Despliegue y recuperación | Pendiente | HTTPS, configuración de producción, revisión de seguridad/costos y estrategia probada de exportación/restauración. |
| 10. Identidad y rediseño, móvil primero | Planificado (acordado 2026-10-09) | Fases 10.0–10.8 de `docs/ux/redesign-plan.md`: nombre/logo y tokens compartidos; navegación; alta rápida de movimientos en ≤ 4 interacciones; Inicio y Estadísticas con gráficas; eliminación de cuenta; movimiento y pulido; después la web. Cada fase con su puerta de salida y capturas antes/después. |
| 11. Publicación en Google Play | **Pospuesto** (uso personal por ahora); depende de los hitos 9 y 10 | Compilación de *release* reproducible y firmada, política de privacidad, eliminación de cuenta, ficha y prueba cerrada (≥ 12 testers durante 14 días, a verificar). Detalle en la sección 6 de `docs/ux/redesign-plan.md`. |

“Implementado” significa que el código y sus comprobaciones automáticas están listos;
no reemplaza la validación manual del usuario. No se presume aceptado un hito sin su prueba.
El backend compartido se construye primero; Flutter consumirá esos contratos, no duplicará
las reglas de negocio.

## Puerta de salida por hito

1. Implementar solo el alcance del hito y documentar decisiones/límites.
2. Ejecutar `npm run check`: lint, pruebas unitarias, API, SQL/RLS y compilación.
3. Validar las migraciones con `npm run db:migrate` (rollback), luego aplicar al
   proyecto personal con `npm run db:migrate -- --apply`. No editar migraciones aplicadas.
4. Entregar una prueba manual corta y registrar resultados conocidos antes de extender el flujo.

Los presupuestos, adjuntos, recurrencias, conversión de divisas y sincronización offline
quedan fuera del primer flujo operativo; requieren decisiones posteriores.

Prioridad vigente: CRUD web/backend implementados, incluido archivado seguro de cuentas
y categorías e importador implementado; siguiente paso: revisar la vista previa y
confirmar personalmente la importación para cerrar el MVP con los datos reales.
Flutter y mejoras visuales adicionales quedan después del MVP. El respaldo real no se
ha subido ni se incluirá en el repositorio. Las entregas siguientes describen el orden
histórico; esta definición de alcance prevalece sobre sus referencias a próximos pasos.

**Actualización 2026-10-09.** A efectos de este plan el MVP se da por cerrado: la importación
real fue confirmada y auditada (7 cuentas, 47 categorías y 1,324 movimientos). El usuario aprobó ampliar el alcance
con los hitos 10 y 11 (ADR 0003): rediseño con la app móvil primero, nueva identidad visual,
ampliaciones de API y base de datos, y publicación en Google Play. Siguiente paso: fase 10.0
de `docs/ux/redesign-plan.md`. Quedan fuera de este alcance el funcionamiento sin conexión,
iOS y el bloqueo biométrico (hito 12 propuesto, sin compromiso). Los diagnósticos están en
`docs/ux/web-audit.md` y `docs/ux/mobile-audit.md`.

## Entrega del hito 4

- Migración `20261009000300_category_operations.sql` validada con rollback y aplicada
  al Supabase personal. No se conservaron categorías de prueba ni se modificó la sesión de Tally.
- `npm run check` pasó: API, interfaz, SQL/RLS, lint y compilación. Se comprobó que
  editar los metadatos de una categoría conserva su tipo y las referencias de movimientos.
- Prueba manual pendiente: en Mi espacio crear Alimentación como gasto y Salario como
  ingreso, elegir color/icono, filtrar por tipo, editar sus nombres y recargar para confirmar persistencia.
- Siguiente hito: movimientos. Flutter y el importador no se modificaron en esta entrega.

## Entrega de los hitos 5 y 6

- Migración `20261009000400_transaction_operations.sql` validada con rollback y aplicada
  al Supabase personal. Las pruebas de escritura remotas se revirtieron sin conservar
  movimientos de prueba; no se modificó la sesión de Tally.
- Backend y Vue permiten registrar ingresos/gastos/transferencias, corregir y anular con
  confirmación, consultar versiones anteriores y actualizar saldos automáticamente.
- Transferencias únicamente entre cuentas de la misma moneda. Tipo inmutable;
  saldos iniciales no editables ni anulables desde este flujo.
- `npm run check` pasó: 21 pruebas API, 32 web, 16 API e2e y 3 suites SQL,
  además de lint, comprobación de tipos y compilación.
- Recorrido Playwright con autenticación/API simuladas: creación de cuenta y categoría,
  gasto de 125.50 desde saldo 1,000 (874.50), corrección a 100 (900) y anulación (1,000).
  La revisión motivó refrescar también el historial al crear cuentas/categorías y comprobar
  peticiones de anulación sin cuerpo. No equivale a una sesión real de usuario en Supabase.
- Prueba personal pendiente: crear dos cuentas HNL y categorías de ingreso/gasto;
  registrar ingreso, gasto y transferencia, comprobar saldos, corregir/anular un movimiento,
  activar Mostrar anulados y consultar Cambios. Recargar para confirmar persistencia.
- Siguiente etapa: Flutter consumiendo la API compartida, después mejoras visuales.

## Base modular web y tema

- Antes de Flutter se separaron Resumen, Cuentas, Categorías y Movimientos en rutas
  independientes con carga diferida, menú adaptable y selector de espacio compartido.
- Tema índigo Claro/Oscuro/Sistema persistente, tokens semánticos y controles con foco
  visible. Guía para futuros módulos en `docs/web-architecture.md`.
- Comprobación en navegador con API simulada: navegación entre módulos, modo oscuro
  en escritorio, modo claro en móvil de 390 px, persistencia al recargar y sin
  desbordamiento horizontal. No requiere cambios de base de datos.

## Archivado y restauración

- Cuentas y categorías: archivado confirmado, restauración y filtros por estado.
  El historial conserva sus referencias y permite filtrar recursos archivados.
- Saldos y totales no cambian al archivar. La opción de inclusión se conserva, aunque
  la cuenta ya no se ofrezca para movimientos nuevos. Correcciones requieren recursos
  activos; anulaciones de movimientos anteriores siguen permitidas.
- Permisos y estados se validan en PostgreSQL; bloqueos de filas protegen la escritura
  financiera frente a archivado concurrente. No se habilitó borrado destructivo.
- Migración `20261009000500_archive_operations.sql` validada con rollback y aplicada
  al Supabase personal, sin conservar datos de ensayo ni modificar la sesión de Tally. Las pruebas
  cubren conservación de historial/saldos, idempotencia, restauración, viewer y aislamiento,
  contratos HTTP y formularios web. `npm run check` pasó: 22 pruebas API, 38 web,
  17 API e2e y 3 suites SQL, además de lint, tipos y compilación.
- Siguiente etapa del MVP: importador con vista previa, mapeo, validación y conciliación.

## Importación del respaldo

- El usuario confirmó importar en un espacio nuevo Respaldo personal, sin mezclar
  cuentas actuales. El módulo tiene vista previa, advertencias y confirmación explícita.
- Lectura local del respaldo real compatible: 7 cuentas, 47 categorías resultantes y
  1,324 movimientos importables. Solo se inspeccionó/normalizó localmente; no se envió
  el respaldo ni se escribieron sus registros en Supabase.
- Pruebas de datos sintéticos cubren ZIP/SQLite, CRC, referencias, fechas, monedas,
  aislamiento, saldos, rollback completo, reintentos y confirmación de la interfaz.
- Migración `20261009000600_backup_import.sql` validada con rollback y aplicada al
  Supabase personal. El ensayo remoto utilizó únicamente datos sintéticos y se revirtió.
  `npm run check` pasó: 25 pruebas API, 41 web, 18 API e2e y 3 suites SQL, además de
  lint, comprobación de tipos y compilación. Lectura del respaldo real comprobada también
  con el worker compilado y una conexión de base simulada, sin escrituras remotas.
- Límites, datos excluidos y decisiones de conciliación en `docs/import-backup.md`.
- El MVP no se considera aceptado con los datos reales hasta que el usuario revise
  los importes y saldos de la vista previa y confirme su importación.

El usuario ya confirmó la importación y pidió su revisión. La auditoría de solo
lectura contra el respaldo coincidió en 7 cuentas, 47 categorías y 1,324 movimientos,
sin diferencias de saldos, metadatos, fechas, notas ni referencias. No hicieron
falta ajustes de saldo inicial. El respaldo no fue versionado.
## Extensión del MVP: estadísticas y configuración

Solicitada después del importador: dos módulos independientes en el menú.
Estadísticas ofrece filtros, totales por moneda, evolución mensual y distribución
por categorías, excluyendo transferencias, apertura y anulaciones. Configuración
permite editar perfil/zona horaria y nombre/moneda base del espacio (owner/admin),
además del tema existente. No se alteran los importes históricos ni se convierte
ninguna moneda. Detalles en `docs/statistics-settings.md`.

Migración 007 validada con rollback y aplicada al Supabase personal. Validación
local: 27 pruebas API, 45 web, 19 contratos HTTP y 3 suites SQL, lint y compilación.
Revisión con Playwright y API simulada para escritorio oscuro y móvil; ningún
movimiento real fue escrito durante estas comprobaciones.

## Flutter: primer flujo

Base modular con ingreso, sesión segura persistente, selección de espacios,
resumen por moneda, consulta de cuentas, actualización y cierre de sesión local.
Tema índigo Claro/Oscuro/Sistema y configuración pública compartida con la web.
Ocho pruebas sintéticas de API, autenticación, saldos exactos, cambio de espacio,
respuesta tardía, tema y limpieza al cerrar sesión. Sin escrituras reales ni
migraciones nuevas. Siguiente etapa: CRUD móviles de cuentas y categorías,
después movimientos y estadísticas/configuración. Instrucciones y limitaciones
en `docs/mobile-architecture.md`.

Validación de esta etapa: `flutter analyze` sin incidencias, ocho pruebas aprobadas,
APK debug compilado. El lanzador npm inicial fue sustituido posteriormente por F5.
No se ha realizado todavía el ingreso real ni verificado persistencia/conectividad
en un Android conectado. Hay un emulador configurado `Pixel_6` disponible para ello.

## Flutter: CRUD de catálogos

Cuentas y categorías en módulos separados: alta/consulta/edición, filtros,
archivado confirmado/restauración y restricciones viewer. Moneda/saldo inicial
de cuenta y tipo ingreso/gasto de categoría inmutables al editar. Colores e iconos
compatibles con la web; importes exactos y altas idempotentes al reintentar.
No se requieren nuevas migraciones ni se modifican datos reales al verificar:
las pruebas usan repositorios y HTTP simulados. Siguiente módulo: Movimientos.

Verificación: análisis Flutter sin incidencias, 19 pruebas aprobadas y APK debug
compilado. Incluye contratos POST/PATCH, conservación del payload tras respuesta
incierta, confirmación/restauración, campos inmutables, permisos y eliminación
de diálogos al caducar la sesión. La comprobación real en Android sigue pendiente.

## Desarrollo Flutter con F5

Se retiraron `apps/mobile/package.json` y `tools/dev-mobile.mjs`. Launch/tasks
para raíz y carpeta móvil preparan solo las variables públicas en un JSON local
ignorado y arrancan el depurador Dart en modo debug. No se modificó la cuenta
Supabase ni se incorporaron credenciales administrativas a la app.

## Flutter: movimientos

Módulo independiente en el menú: historial paginado, filtros, totales por moneda,
registro de gastos/ingresos/transferencias, corrección con tipo inmutable,
anulación confirmada e historial de cambios. Recursos archivados se conservan
en filtros/historial pero no en altas; las transferencias requieren cuentas
distintas de la misma moneda. Creaciones con UUID/payload estable al reintentar;
restricciones viewer y limpieza por cambio de espacio/sesión.
No requiere migraciones ni cambios de API. Verificación con datos sintéticos,
sin escribir movimientos personales. Siguiente etapa: estadísticas.

Validación: `flutter analyze` sin incidencias, 27 pruebas aprobadas y APK debug
compilado. Las pruebas del módulo cubren contrato HTTP, ingreso/gasto, importe
positivo y exacto, transferencia, reintento estable, corrección, paginación viewer
y confirmación de anulación. Pendiente comprobar el flujo con la sesión real
en Android; no se han escrito datos personales durante esta implementación.

## Flutter: estadísticas

Módulo independiente con fechas inclusivas, cuenta/moneda, totales, neto,
evolución mensual y distribución por categorías con porcentajes. API compartida
aplica zona horaria del perfil y excluye apertura, transferencias y anulaciones.
Importes exactos con BigInt, monedas separadas, cuentas archivadas disponibles
para consulta y acceso viewer. Reportes anteriores se ocultan al cambiar filtros;
respuestas tardías de espacios abandonados no se muestran.
No requiere migraciones ni escrituras personales. Siguiente etapa: configuración.

Validación: análisis Flutter sin incidencias, 33 pruebas aprobadas y APK debug
compilado. Estadísticas prueba contratos HTTP, precisión de proporciones con
importes grandes, gráficas/categorías, estados vacío/error, filtros y descarte
de respuestas tardías. La comprobación con sesión real en Android queda pendiente.

## Flutter: configuración

Configuración reemplaza Apariencia en el menú de la app: perfil (nombre/zona
horaria), espacio financiero (nombre/moneda base, owner/admin) y tema índigo
local. Actualiza los metadatos del selector al guardar, sin conversiones monetarias
ni cambios de movimientos históricos. Member/viewer solo pueden editar su perfil.
Endpoints compartidos GET /me, PATCH /me/settings y PATCH /workspaces/:id/settings.
No hay migraciones ni cambios de Supabase. Siguiente etapa: registro móvil.

Validación: `flutter analyze` sin incidencias, 38 pruebas aprobadas y APK debug
compilado. Configuración cubre contratos HTTP, validaciones, edición de perfil
para viewer, restricciones member, metadatos del espacio y errores/reintentos.
No se modificaron perfiles ni espacios reales durante estas comprobaciones.

## Flutter: registro

Crear cuenta disponible en ingreso. Contraseña mínima de ocho caracteres,
confirmación coincidente y ojos independientes. Supabase Auth compartido con
web: distingue sesión inmediata de confirmación por correo, limpia contraseñas
y bloquea envíos simultáneos. Errores genéricos sin información privada.
No se crearon cuentas reales ni enviaron correos durante las pruebas.

Validación: análisis limpio, 41 pruebas aprobadas y APK debug compilado.
Registro cubre coincidencia/mínimo de contraseñas, ojos, confirmación por correo,
limpieza de campos, bloqueo de envíos simultáneos y errores sanitizados.
