# Wallet de cuentas (Android)

En Cuentas, las cuentas activas se muestran como tarjetas apiladas. Se puede
seleccionar tocando su cabecera, deslizando horizontalmente o con las flechas.
Se muestran hasta cuatro tarjetas a la vez; el gesto y las flechas recorren todas.
La selección conserva la opción de editar y archivar. Las archivadas mantienen
su lista y acción de restaurar; los lectores no pueden modificar cuentas.

Movimientos muestra una pila compacta con la cuenta activa al frente y los bordes
de las siguientes. Deslizar horizontalmente cambia de cuenta al completar el
gesto; un arrastre corto vuelve a su posición sin consultar. Tocar la tarjeta o
«Cambiar cuenta» abre una hoja inferior con tarjetas y búsqueda local por nombre.
Explorar, buscar o cerrar la hoja no
consulta movimientos. Elegir una cuenta distinta aplica una sola consulta;
«Todas las cuentas» quita únicamente el filtro de cuenta. Se conservan búsqueda,
tipo, categorías y fechas. Una selección nueva limpia las filas anteriores
mientras carga; las respuestas tardías no sustituyen la selección vigente.
La tarjeta general cuenta cuentas, sin sumar monedas distintas. Los totales
existentes siguen separados por moneda.

Nombre, icono y color se guardan en los campos existentes. `cardDesign` añade
los fondos `plain`, `gradient`, `rings`, `waves`, `diagonal` y `dots`; la API devuelve
`card_design`. El editor muestra una vista previa, 18 colores rápidos y barras de
tono, saturación y brillo para elegir cualquier color RGB sin escribir su código.
El hexadecimal se muestra como referencia y se guarda automáticamente.
El contraste se elige automáticamente entre texto blanco y negro. Los saldos
respetan Privacidad y las animaciones respetan «Quitar animaciones» del sistema.

El alta y la edición se abren en una hoja inferior con secciones Cuenta y Diseño.
La vista previa compacta se oculta al aparecer el teclado; el botón Guardar queda
fijo encima de este. Cambiar de sección conserva los campos y su validación.
Durante el guardado no se puede cerrar la hoja ni enviar otro intento.
Las tarjetas animan el color de la vista previa, su profundidad al seleccionarlas
y una inclinación leve que sigue el arrastre. El selector despliega las tarjetas
con una entrada escalonada y realza la elegida durante el cierre, mientras carga
el filtro sin esperar a que termine la animación.

Las preferencias se comparten entre dispositivos y módulos. Los respaldos
nativos exportan/importan el fondo; los respaldos antiguos usan `plain`.
Las escrituras antiguas que omiten `cardDesign` conservan el fondo actual.

## Puesta en servicio

1. Validar y aplicar las nuevas migraciones
   `20261111000100_account_wallet_design.sql` y
   `20261111000200_account_wallet_backups.sql` y
   `20261111000300_account_wallet_patterns.sql` con el procedimiento del proyecto
   (`npm run db:migrate`, después `npm run db:migrate -- --apply`).
2. Publicar el backend actualizado; sus consultas requieren la nueva columna.
3. Recompilar e instalar la APK.

Las pruebas locales usan datos sintéticos. No aplican migraciones ni publican
cambios en la base de datos real. La prueba física pendiente incluye gestos,
selección rápida entre cuentas, editar el aspecto y volver a Movimientos.
