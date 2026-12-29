# Importación de Money Manager

La app móvil también importa este formato desde **Más → Respaldos**.
Para exportar/restaurar el formato nativo `.pisto.json`, consultar [Respaldos móviles](mobile-backups.md).

## Uso

1. En la web, abrir Respaldos → Traer un respaldo y elegir o soltar un `.mmbackup` (máximo 8 MB). Se analiza
   solo, sin guardar nada.
2. Comprobar la zona de las fechas originales: Honduras UTC−06:00 o UTC. Al cambiarla se analiza otra vez.
3. Revisar cuentas, saldos y ejemplos de importes.
4. Verificar los importes contra la aplicación anterior. Se interpretan los enteros como
   centavos: 100 unidades del respaldo representan 1.00. Si no coinciden, no confirmar.
5. Revisar los avisos y pulsar «Crear espacio». Se crea uno nuevo con el nombre propuesto, que se puede
   cambiar, sin modificar los existentes, y se abre al terminar.

La vista previa caduca en 15 minutos y se pierde al reiniciar la API. Si caduca con la
pantalla abierta, se analiza de nuevo al crear. Si la respuesta se pierde, reintentar la misma
confirmación es seguro: el respaldo idéntico vuelve al mismo espacio, sin duplicados.
El MVP importa instantáneas, no sincroniza respaldos posteriores sobre el espacio existente.
Un respaldo cambiado constituye una nueva instantánea para un espacio nuevo.

## Mapeo y conciliación

- Cuentas: nombre, moneda, inclusión en el total y estado archivado. Tipo inicial Otra,
  editable después. No se infiere el tipo de cuenta de iconos externos.
- Categorías: nombre, ingreso/gasto, color RGB y estado archivado. Icono inicial General.
- Ingresos/gastos: importe en moneda de la cuenta, fecha local, nota y referencias
  obtenidas de enlaces activos de origen. Sin categoría: categorías explícitas de importación.
- Transferencias: dos cuentas distintas de la misma moneda e importes iguales. El formato
  antiguo omite importe/moneda de destino; solo en misma moneda se infiere importe igual.
- Fechas sin hora: mediodía en la zona seleccionada, sin inventar una hora original.
- Movimientos eliminados en origen: omitidos. Cuentas/categorías retiradas se conservan
  archivadas para no perder las referencias del historial.
- Saldo inicial conciliado = saldo final del respaldo menos el efecto de los movimientos
  importados. Puede ser negativo. Antes de crear se ve el saldo final; este se registra como saldo
  inicial, no como ingreso/gasto, con fecha técnica 01/01/1900. No es un movimiento original.
- Los saldos calculados se contrastan nuevamente dentro de la transacción PostgreSQL;
  cualquier diferencia revierte todo, incluido el espacio nuevo.

Fotos, presupuestos, recordatorios, etiquetas, tasas e importes alternativos, perfiles y
datos de sincronización no forman parte del MVP. No se copian tablas del respaldo:
el adaptador produce cuentas, categorías y movimientos del modelo canónico.

## Privacidad y límites

El usuario envía el archivo únicamente a la API propia al elegirlo. No se usa
Supabase Storage ni se persiste el respaldo. SQLite se abre en modo solo lectura,
sin extensiones y en un temporal del sistema eliminado al finalizar. La lectura corre
en un worker con límite de memoria y tiempo (15 s); solo se extrae MyFinance.db del ZIP,
con comprobación CRC, nombres coherentes y límite descomprimido de 32 MB. No se extraen
archivos o fotos mediante rutas del ZIP.

La API exige Node >=24.12.0 (ya requerido por el proyecto) para SQLite nativo. Hasta 100
cuentas, 1,000 categorías de origen y 10,000 movimientos; rechaza monedas distintas de
HNL/USD/EUR, referencias ambiguas, fechas inválidas y formatos monetarios incompatibles.
No redondea importes fuera de rango ni recorta notas largas silenciosamente.

Se conserva únicamente el plan normalizado en memoria durante 15 minutos: máximo dos
vistas previas por usuario, ocho globales y dos lectores concurrentes. No registrar
notas, nombres, importes, base64 o el plan en logs. Reiniciar la API borra las vistas
previas. La confirmación no acepta datos financieros editados desde el cliente, solo
el identificador privado de vista previa, nombre y confirmación explícita.

`import_runs` conserva huella SHA-256 de la base, autor y espacio de destino;
`import_references` registra identificadores externos/canónicos. RLS protege su consulta.
Identificadores canónicos están separados por usuario. La operación SQL es atómica,
requiere rol de escritura en el espacio desde el que se inició y crea un espacio propio.

Endpoints: `POST /api/v1/workspaces/:workspaceId/imports/preview` y `/confirm`.
Migración: `20261009000600_backup_import.sql`. Las pruebas generan SQLite/ZIP sintéticos
en temporales; no contienen el archivo personal ni sus registros.
