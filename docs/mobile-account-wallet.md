# Wallet de cuentas (Android)

En Cuentas, las cuentas activas se muestran como tarjetas apiladas. Se puede
seleccionar tocando su cabecera, deslizando horizontalmente o con las flechas.
Se muestran hasta cuatro tarjetas a la vez; el gesto y las flechas recorren todas.
La selección conserva la opción de editar y archivar. Las archivadas mantienen
su lista y acción de restaurar; los lectores no pueden modificar cuentas.

Movimientos ofrece un carrusel compacto: «Todas las cuentas» quita únicamente
el filtro de cuenta. Las demás tarjetas aplican `accountId` y conservan búsqueda,
tipo, categorías y fechas. Una selección nueva limpia las filas anteriores
mientras carga; las respuestas tardías no sustituyen la selección vigente.
La tarjeta general cuenta cuentas, sin sumar monedas distintas. Los totales
existentes siguen separados por moneda.

Nombre, icono y color se guardan en los campos existentes. `cardDesign` añade
los fondos `plain`, `gradient` y `rings`; la API devuelve `card_design`. El editor
muestra una vista previa, una paleta y un campo hexadecimal para colores propios.
El contraste se elige automáticamente entre texto blanco y negro. Los saldos
respetan Privacidad y las animaciones respetan «Quitar animaciones» del sistema.

Las preferencias se comparten entre dispositivos y módulos. Los respaldos
nativos exportan/importan el fondo; los respaldos antiguos usan `plain`.
Las escrituras antiguas que omiten `cardDesign` conservan el fondo actual.

## Puesta en servicio

1. Validar y aplicar las nuevas migraciones
   `20261111000100_account_wallet_design.sql` y
   `20261111000200_account_wallet_backups.sql` con el procedimiento del proyecto
   (`npm run db:migrate`, después `npm run db:migrate -- --apply`).
2. Publicar el backend actualizado; sus consultas requieren la nueva columna.
3. Recompilar e instalar la APK.

Las pruebas locales usan datos sintéticos. No aplican migraciones ni publican
cambios en la base de datos real. La prueba física pendiente incluye gestos,
selección rápida entre cuentas, editar el aspecto y volver a Movimientos.
