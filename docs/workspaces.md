# Espacios financieros

Cada espacio separa cuentas, categorías, movimientos y permisos. No se combinan saldos entre espacios.

## Uso

En web y app el selector de la cabecera muestra siempre el nombre y moneda del espacio activo, incluso si solo hay uno. Ofrece cambiar de espacio, crear y gestionar. La sección **Espacios** está en el menú web y en **Más** de la app.

La creación pide nombre, moneda base (HNL, USD o EUR) y permite incluir las 14 categorías predeterminadas. No crea cuentas ni movimientos ficticios. El creador es propietario y se selecciona el espacio nuevo. Todos los usuarios autenticados pueden crear su propio espacio, aunque sean lectores de otro.

Propietarios y administradores pueden editar nombre y moneda base. Cambiar esta moneda no convierte saldos ni modifica las monedas de las cuentas. La creación de espacios y la importación son acciones independientes; el importador mantiene su propia conciliación y no añade categorías predeterminadas al respaldo.

La selección se recuerda por usuario y dispositivo; si ya no tiene acceso al espacio recordado se elige uno disponible. La web también admite enlaces con `?workspace=<id>` y mantiene ese parámetro al cambiar. La app usa preferencias locales, no datos financieros ni tokens. No se reutiliza la antigua preferencia web global entre usuarios.

Cada espacio tiene un color y un icono para reconocerlo. Se guardan solo en el teléfono o navegador donde se eligen; sin elegirlos, se proponen por el nombre y el orden. Cualquiera puede cambiarlos, también quien solo puede mirar.

Al cambiar de espacio se reconstruyen las pantallas financieras para evitar mezclar datos. La web avisa si se ha interactuado con un formulario o está abierto el panel de movimientos; no cambia mientras haya una escritura de API en curso. En la app se cambia desde la pantalla principal: las pantallas de edición se abren encima y no tienen ese selector; el formulario de espacios avisa antes de descartar cambios y bloquea la salida mientras guarda. Los formularios de movimientos muestran su espacio destino.

Los respaldos importados se seleccionan automáticamente al terminar, en ambas plataformas. No hay eliminación, archivado de espacios ni gestión de invitaciones en este alcance.

## Backend

- `POST /api/v1/workspaces`: `operationId` UUID v4, `name`, `baseCurrency`, `defaultCategories` booleano.
- La edición reutiliza `PATCH /api/v1/workspaces/:id/settings` y los permisos existentes.
- La lista sigue siendo la de la identidad (`GET /api/v1/me`), filtrada por RLS.

`supabase/migrations/20261011000200_workspace_creation.sql` añade una función transaccional y recibos privados de creación. El bloqueo por usuario/operación hace seguros los reintentos con idénticos datos. Reutilizar un intento con datos diferentes se rechaza. Ni propietarios ni permisos vienen del cliente.

Los formularios conservan el identificador y datos del intento cuando no se confirmó el resultado. Antes de empezar otro intento, revisar la lista para evitar una segunda creación intencional.

La migración contiene una instantánea versionada del catálogo de categorías; la prueba de integración comprueba que coincide con `supabase/seeds/default-categories.json`. Cambiar el catálogo requiere una migración nueva, no editar migraciones aplicadas.

Antes de probar la creación contra Supabase, validar con `npm run db:migrate` y aplicar con `npm run db:migrate -- --apply`. El comando usa la conexión personal configurada; no cambia la sesión CLI de Supabase. Publicar backend/web y generar otra APK es un paso separado. Las pruebas locales usan datos sintéticos y no limpian la base de datos real.
