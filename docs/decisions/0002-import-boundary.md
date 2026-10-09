# ADR 0002: Límite de importación

- Estado: aceptada
- Fecha: 2026-10-04

## Decisión

El archivo `.mmbackup` se tratará como un formato externo. Su SQLite orientará el mapeo de datos, pero no definirá tablas, nombres ni mecanismos de sincronización del nuevo sistema.

## Reglas

- El respaldo no se almacena en Git.
- La lectura se realiza en modo de solo lectura y en almacenamiento temporal.
- La importación presenta una vista previa antes de escribir.
- La operación completa confirma o revierte como una unidad.
- Los identificadores externos se conservan para lograr idempotencia.

## Implementación del MVP

El usuario confirmó importar en un espacio nuevo, sin mezclar las cuentas existentes.
El adaptador de ejecución se ubica en `apps/api/src/imports/adapters` para distribuirse
con la API; `tools/money-manager-importer` conserva la inspección local. El servidor
normaliza en un worker, conserva una vista previa temporal y confirma mediante una
función PostgreSQL atómica. La huella de la base y las referencias externas previenen
duplicados del mismo respaldo por usuario. Respaldos diferentes generan instantáneas
separadas; no se implementa sincronización incremental. Consultar `docs/import-backup.md`.
