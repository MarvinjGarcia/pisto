# Plan de trabajo

## Alcance y reglas

Vue para web, Flutter para Android y NestJS/Fastify como API compartida. Supabase
alojado para PostgreSQL y autenticación; no modificar la sesión de Tally ni exigir Docker.
Diseño multiusuario con espacios financieros, RLS y roles. Nunca versionar secretos,
respaldos reales ni datos personales. El respaldo `.mmbackup` guía el adaptador de
importación, no el modelo canónico. Las escrituras financieras deben ser atómicas;
importes en unidades menores exactas y saldos derivados de movimientos.

## Hitos y aceptación

| Hito | Estado | Criterios de aceptación |
| --- | --- | --- |
| 1. Base técnica y Supabase | Implementado | Monorepo, entornos ignorados, conexión TLS y migraciones versionadas; pruebas de aislamiento. |
| 2. Autenticación web | Implementado; usuario ya registrado | Registro, confirmación de contraseña, login/logout, rutas privadas y token verificado en API. |
| 3. Cuentas financieras | Implementado; prueba de uso pendiente | Crear/listar/editar, saldo inicial atómico, reintentos sin duplicados y totales por moneda; viewer no escribe. |
| 4. Categorías | Implementado; prueba de uso pendiente | Crear/listar/editar ingresos y gastos con color/icono, tipo inmutable y aislamiento por espacio. |
| 5. Movimientos | Pendiente | Ingresos, gastos y transferencias atómicas; cuenta/categoría válidas del mismo espacio; saldos exactos e idempotencia. |
| 6. Historial y resumen | Pendiente | Paginación, filtros por fecha/cuenta/categoría y resumen sin mezclar monedas. |
| 7. Importación del respaldo | Pendiente | Lectura local, vista previa, mapeo al modelo canónico, validación, conciliación de saldos y prevención de duplicados. |
| 8. Flutter funcional | Estructura inicial; flujos pendientes | Autenticación y flujos financieros contra la misma API; pruebas en Android. |
| 9. Despliegue y recuperación | Pendiente | HTTPS, configuración de producción, revisión de seguridad/costos y estrategia probada de exportación/restauración. |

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

## Entrega del hito 4

- Migración `20261009000300_category_operations.sql` validada con rollback y aplicada
  al Supabase personal. No se conservaron categorías de prueba ni se modificó la sesión de Tally.
- `npm run check` pasó: API, interfaz, SQL/RLS, lint y compilación. Se comprobó que
  editar los metadatos de una categoría conserva su tipo y las referencias de movimientos.
- Prueba manual pendiente: en Mi espacio crear Alimentación como gasto y Salario como
  ingreso, elegir color/icono, filtrar por tipo, editar sus nombres y recargar para confirmar persistencia.
- Siguiente hito: movimientos. Flutter y el importador no se modificaron en esta entrega.
