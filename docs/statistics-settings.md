# Estadísticas y configuración

## Estadísticas

- Ruta web `/dashboard/statistics`; API `GET /api/v1/workspaces/:id/statistics`.
- Parámetros `from` y `to` en formato YYYY-MM-DD, ambos incluidos, con intervalo
  máximo de 3,660 días. Opcionales: `accountId` y `currency` (tres letras mayúsculas).
- Totales exactos en unidades menores, neto, cantidad de movimientos, evolución
  mensual y distribución por categorías de ingreso y gasto, separados por moneda.
- Incluye historial de cuentas/categorías archivadas. Excluye transferencias,
  saldos iniciales y movimientos anulados; no es un informe de saldo patrimonial.
- Las fechas y los meses usan la zona horaria del perfil. Los meses sin actividad
  dentro del intervalo aparecen con cero para monedas que tengan actividad.
- Lecturas con RLS y snapshot coherente. Viewer puede consultar su espacio;
  no se cargan todos los movimientos ni se convierten divisas en el navegador.
- Gráficos de barras nativos HTML/CSS, importes visibles y etiquetas para no
  depender del color, sin servicio externo de analítica.

## Configuración

- Ruta web `/dashboard/settings`.
- `PATCH /api/v1/me/settings`: `displayName` y `timezone` IANA válida para Node
  y PostgreSQL. Cada usuario modifica únicamente su propio perfil.
- `PATCH /api/v1/workspaces/:id/settings`: `name` y `baseCurrency`.
  Solo owner/admin, comprobados en API y política PostgreSQL. La migración
  `20261009000700_workspace_settings.sql` habilita exclusivamente esas columnas.
- La moneda base es un valor de referencia; no convierte ni reescribe cuentas,
  transacciones, saldos o importaciones existentes.
- Tema Claro/Oscuro/Sistema reutiliza la preferencia local del navegador,
  no crea otra configuración paralela. Los tokens índigo sirven a ambos módulos.
- No incluye cambio de contraseña/correo, gestión de miembros ni eliminación
  de datos. Esas funciones requieren un flujo separado.
