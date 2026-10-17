# Inicio animado de Pisto

La primera pantalla Flutter se pinta mientras se cargan configuración, sesión
segura y tema. La carga de espacios reutiliza la misma entrada de marca:
isotipo con aparición/escala suave, logotipo y «Tu dinero, más claro».
La entrada dura hasta 1.5 segundos y el pulso es discreto; no se añade un tiempo
mínimo ni se bloquean los datos con un sleep. Si la carga termina antes, se
retira la pantalla inmediatamente. El contenido entra con un fundido corto.

Después de cinco segundos, la pantalla cambia con una transición al aviso real
de que está despertando el servidor gratuito. Un indicador indeterminado deja
claro que la aplicación sigue trabajando, sin inventar un porcentaje.
No simula porcentajes ni dispara solicitudes adicionales. Los errores conservan
el botón Reintentar. La biometría sigue por encima del navegador y nunca se
revela contenido financiero antes de desbloquear. Su pantalla usa la misma marca
pero sin pulso de carga; los controles de desbloqueo están disponibles sin espera.

Colores y tipografía salen del tema existente; el logo reutiliza sus trazos
vectoriales. «Quitar animaciones» del sistema elimina entrada, pulso y fundido.

Pruebas: `flutter test test/startup_test.dart`.
Previews estáticos de claro/oscuro, solo para revisión local:

```powershell
flutter test test/startup_test.dart --update-goldens --dart-define=PISTO_STARTUP_PREVIEW=true
```

Los PNG quedan en `output/previews/` (ignorado por Git). No se usan como assets
de la aplicación. Para verlo en un Android instalado se necesita una nueva APK;
los previews no prueban el splash nativo ni el diálogo biométrico del dispositivo.
