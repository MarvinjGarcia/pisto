# Respaldos móviles de Pisto

En **Más → Respaldos**:

- **Guardar una copia:** solicita una instantánea del espacio seleccionado y abre el selector del sistema para guardar un `.pisto.json`. El archivo lleva el día y la hora del teléfono (`pisto-2026-12-28-1633.pisto.json`). La fecha del último guardado se recuerda en ese teléfono, por espacio, y se ve arriba y en Más: no sabe de copias hechas en otro. Pasados treinta días va en ámbar; quien nunca ha guardado ninguno no recibe avisos. Con «Atrás» mientras se prepara, la app lo explica y deja salir sin guardar.
- **Exportar a Excel:** los movimientos en un CSV (`pisto-movimientos-….csv`) que se arma en el teléfono a partir de la misma instantánea (`movements_sheet.dart`). Una fila por cuenta que se mueve, así que la suma de «Importe» de una cuenta da su saldo; una transferencia son dos. Sin los anulados, en la hora del teléfono, con comas, punto decimal y la marca de UTF-8 que necesita Excel. Un texto que empieza por `=`, `+`, `-` o `@` lleva un apóstrofo delante para que no se ejecute como fórmula. No cuenta como respaldo.
- **Traer un respaldo:** en su propia pantalla. Se elige un `.pisto.json` o un `.mmbackup`, se analiza solo sin escribir datos, se revisan saldos y avisos y se confirma una vez con «Crear espacio». El botón, el avance y los errores van abajo, siempre a la vista. El nombre propuesto es el que tenía el espacio, con «(respaldo)» si ya hay uno igual. Con los importes ocultos, «Mostrar» los enseña solo ahí. Si ese archivo ya se trajo, se ofrece abrir su espacio.

La restauración crea otro espacio, nunca mezcla o sobrescribe espacios existentes. Al terminar, la app selecciona el espacio restaurado. Reintentar la misma confirmación no duplica los datos. Las vistas previas caducan a los 15 minutos; pueden perderse al reiniciar el backend. Se admite un máximo de dos vistas previas simultáneas por usuario.

La app cuenta esos 15 minutos desde que recibió la vista previa, no con la hora de caducidad: con el reloj del teléfono adelantado parecería caducada siempre. Si caducó o el servidor ya no la tiene, analiza otra vez el mismo archivo y sigue, una sola vez. Las vistas previas se recuerdan por archivo y zona horaria (`ApiBackupRepository`), así que volver a mirar lo mismo no gasta otra de las dos; al llegar al límite se dice desde qué hora se puede. Si no llega la respuesta al confirmar, el nombre queda fijo y se puede reintentar.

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
