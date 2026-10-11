# Respaldos móviles de Pisto

En **Más** hay dos acciones independientes:

- **Exportar respaldo:** solicita una instantánea del espacio seleccionado y abre el selector del sistema para guardar un `.pisto.json`.
- **Importar respaldo:** permite elegir `.pisto.json` o `.mmbackup`, analizarlo sin escribir datos, revisar saldos y advertencias y confirmar explícitamente.

La restauración crea otro espacio, nunca mezcla o sobrescribe espacios existentes. Al terminar, la app selecciona el espacio restaurado. Reintentar la misma confirmación no duplica los datos. Las vistas previas caducan a los 15 minutos; pueden perderse al reiniciar el backend. Se admite un máximo de dos vistas previas simultáneas por usuario.

Los miembros con rol de solo lectura pueden exportar, pero no importar. El backend verifica acceso mediante la sesión y RLS: no acepta propietarios ni permisos del archivo.

## Formato nativo v1

JSON con `format: "pisto"`, `version: 1`, fecha de exportación, nombre y moneda del espacio, cuentas, categorías y movimientos con sus entradas contables. Los importes son cadenas de enteros en unidades menores, no números flotantes.

Se conservan tipos de cuenta, inclusión en totales, colores/iconos de categorías, fechas, notas, saldos iniciales, estado archivado y movimientos anulados. Los identificadores se regeneran por usuario y contenido; el saldo calculado debe coincidir con el declarado antes de guardar.

No incluye usuarios, credenciales, permisos, preferencias del dispositivo ni historial de ediciones. Es un respaldo del estado financiero de **un espacio**, no una copia administrativa de toda la base de datos. Tampoco es compatible con la restauración de Money Manager.

Límites: 8 MiB, 100 cuentas, 1.002 categorías y 10.000 movimientos. La exportación falla si el espacio excede estos límites o no puede restaurarse íntegramente; nunca entrega un respaldo parcial.

El archivo no está cifrado. Guardarlo en un lugar privado y no subirlo al repositorio. `*.mmbackup` y `*.pisto.json` están ignorados por Git. El selector Android no requiere acceso general al almacenamiento: el usuario elige el archivo/destino.

Para `.mmbackup`, elegir la zona de las fechas originales (Honduras por defecto). Pisto conserva las fechas con su zona y precisión originales, sin ese ajuste.

## Backend y publicación

Rutas autenticadas bajo `/api/v1/workspaces/:workspaceId/imports`:

- `GET /export`: formato nativo; lectura transaccional consistente, `Cache-Control: no-store`.
- `POST /preview`: analiza ambos formatos sin cambios financieros.
- `POST /confirm`: restaura atómicamente en un espacio nuevo con confirmación explícita.

La migración `supabase/migrations/20261011000100_pisto_backup.sql` añade `private.import_pisto_backup`; no modifica datos existentes ni requiere limpiar la base de datos. Antes de usar la restauración nativa en producción, validar las migraciones con `npm run db:migrate` (simulación con rollback), aplicarlas con `npm run db:migrate -- --apply`, publicar el backend actualizado y generar/instalar una nueva APK.

Este cambio se verificó localmente con datos sintéticos. La integración del selector con el almacenamiento de un Android físico debe comprobarse al instalar la nueva APK. No se importó el respaldo personal durante las pruebas.
