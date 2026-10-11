# Limpieza manual del proyecto personal

No usar `supabase db reset` ni incluir borrados en migraciones/despliegues.
Se conservan Auth, perfil, tablas, políticas RLS, funciones y migraciones.
El catálogo inicial versionado está en `supabase/seeds/default-categories.json`:
10 categorías de gastos y 4 de ingresos, sin datos financieros ni usuarios reales.
`seedCategories` en `tools/database-maintenance.mjs` permite aplicarlo a un espacio
explícito sin duplicar nombres/tipos ni modificar categorías existentes.
No se ejecuta automáticamente al registrarse ni al importar un respaldo.

El script de limpieza es deliberadamente específico al proyecto personal y
requiere que exista un único usuario, cuyo UUID debe indicarse explícitamente.
Aborta si aparecen otros usuarios o tablas públicas desconocidas. No cambia
la sesión de Supabase CLI ni accede a proyectos del trabajo.

Vista previa desde la raíz:

```powershell
npm run db:clean:preview -- --keep-user=UUID_DEL_USUARIO
```

Aplicación, únicamente después de revisar el alcance:

```powershell
node tools/reset-personal-database.mjs --keep-user=UUID_DEL_USUARIO --apply --confirm=loasrjnvhsalzwcinucl
```

Antes de borrar, obtiene una copia de todos los registros de la aplicación en
una transacción que bloquea escrituras; verifica su SHA-256. Se guarda fuera del
repositorio, en `C:/PROJECTS/MM/private/database-backups/`, en una carpeta única.
En Windows, la carpeta limita los permisos a la cuenta que ejecuta el script.
Contiene datos financieros privados: no compartir ni subir a Git. No contiene
contraseñas, tokens ni claves de Supabase; Auth no se modifica.

El formato `pisto-financial-snapshot-v1` contiene cada fila como texto JSON crudo
para conservar números exactos y precisión de fechas. Para una restauración,
revisar primero el usuario/proyecto, esquema y datos posteriores: restaurar las
tablas en orden inverso a `dataTables`, en una transacción, mediante
`json_populate_recordset(NULL::public.nombre_tabla, $1::json)` usando un array
construido a partir de esas filas **sin parsear y redondear sus valores bigint**.
El perfil se conserva y no hay que recrear el usuario de Auth. No restaurar
automáticamente sobre datos nuevos; requiere autorización específica.

Resultado: un espacio Personal (HNL), usuario propietario, 14 categorías y cero
cuentas/movimientos/importaciones. El historial de importaciones se elimina,
permitiendo volver a importar el mismo `.mmbackup` en un espacio independiente.
Recargar la web/reabrir la app para descartar IDs de espacios antiguos en memoria.
