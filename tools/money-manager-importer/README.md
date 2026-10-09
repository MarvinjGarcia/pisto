# Money Manager importer

El adaptador de ejecución vive en `apps/api/src/imports/adapters/money-manager.ts`
para compilarse y distribuirse con la API; este directorio conserva herramientas locales.

`inspect-backup.mjs` inspecciona localmente esquema, tipos y cantidades, sin imprimir
nombres, notas, saldos ni perfiles personales. Recibe una ruta absoluta al respaldo.
No copiar respaldos reales al repositorio. Las pruebas usan fixtures sintéticos.
Consulta `docs/import-backup.md` para mapeo, privacidad, límites y uso del módulo web.
