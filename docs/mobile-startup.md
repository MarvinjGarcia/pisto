# Inicio animado de Pisto

La primera pantalla Flutter se pinta mientras se cargan configuración, sesión
segura y tema. La carga de espacios reutiliza la misma entrada de marca:
isotipo con aparición/escala suave, logotipo y «Tu dinero, más claro».
La entrada dura hasta 1.5 segundos y el pulso es discreto; no se añade un tiempo
mínimo ni se bloquean los datos con un sleep. Si la carga termina antes, se
retira la pantalla inmediatamente.

«Preparando tu espacio…» espera a que el isotipo termine su entrada: nunca se
pinta encima de él. Al llegar los datos, las tarjetas que asoman abajo **suben
y se vuelven la billetera** (vuelan al ancla `wallet-deck` de Inicio; si Inicio
no la tiene a la vista, suben y se apagan) mientras el logotipo va a su sitio.
El saludo de temporada («¡Llegó Navidad!») espera a que la cortina se haya ido
del todo (`BootCurtain.showing`).

Desde **iniciar sesión** no hay corte: el formulario se funde (340 ms) y sube un
poco, y la app entra con la misma entrada de marca y la misma cortina que al
abrirla. Si la sesión se pierde a medio fundido, el formulario vuelve entero. Al
**desbloquear** con huella o con la protección de un espacio, la pantalla de
bloqueo se funde y se agranda sobre la app (`LockCover`).

Si el servidor gratuito está dormido, a los pocos segundos la pantalla se abre
para la espera: el logotipo sube, las tarjetas de la billetera crecen y la
mascota duerme encima, en grande. Arriba dice «Pisto se está despertando» y
cuánto falta, con una barra de avance. Las dos cosas salen de lo que tardaron los
últimos arranques en frío en ese teléfono (`ServerWarmup.estimate`); sin una
medida no se inventa: la barra va y viene y el texto dice «Puede tardar un
minuto». Al contestar, la mascota bosteza («Ya despertó») y la cortina lleva el
logotipo a su sitio en Inicio.

**«Jugar mientras»** abre los juegos en esa misma pantalla (Junta pisto, La ruta y
Equilibrio); no se ponen solos. Una partida empezada sigue aunque cambie la
pantalla de espera, y queda guardada para seguirla en Más → Juegos (ver «Juegos» en
`mobile-architecture.md`). No se ofrecen con «Quitar animaciones», con letra muy grande
o si no hay alto. En pantallas bajas la mascota y las tarjetas se achican, y con
letra muy grande quedan solo la mascota pequeña, el texto y la barra.

La espera no dispara solicitudes adicionales. Los errores conservan el botón
Reintentar, y si los espacios no habían cargado se vuelven a pedir solos cuando el
servidor contesta.

Quien ya abrió la app antes tiene su Inicio guardado, pero ve la misma espera: la
cortina del arranque (`BootCurtain`) no se abre mientras el servidor no conteste.
Ahí «Jugar mientras» abre los juegos de siempre (Más → Juegos), que avisan cuando
Pisto despierta, y «Ver lo guardado» abre la cortina sobre lo último que llegó,
con la espera en una tarjeta arriba. Al contestar dice «¡Listo!» un momento y se
abre sobre Inicio. Sin conexión no se detiene: se entra directo a lo guardado
(ver «La espera del servidor» en `mobile-architecture.md`).

La biometría sigue por encima del navegador y nunca se
revela contenido financiero antes de desbloquear. Su pantalla usa la misma marca
pero sin pulso de carga; los controles de desbloqueo están disponibles sin espera.

Colores y tipografía salen del tema existente; el logo reutiliza sus trazos
vectoriales. «Quitar animaciones» del sistema elimina entrada, pulso y fundido.

Pruebas: `flutter test test/startup_test.dart test/startup_wait_test.dart
test/entry_motion_test.dart test/server_asleep_test.dart test/lock_cover_test.dart`. Para
verlo sin esperar a un servidor dormido, la app de muestra
(`tools/ux-audit/mobile/build.mjs`) acepta en la dirección `?in=1&asleep=60000`
(duerme 60 s; con 0, sin conexión), `&usual=25` (lo que «suele» tardar) y
`&slow=60000` (la primera carga).
Previews estáticos de claro/oscuro, solo para revisión local:

```powershell
flutter test test/startup_test.dart --update-goldens --dart-define=PISTO_STARTUP_PREVIEW=true
```

Los PNG quedan en `output/previews/` (ignorado por Git). No se usan como assets
de la aplicación. Para verlo en un Android instalado se necesita una nueva APK;
los previews no prueban el splash nativo ni el diálogo biométrico del dispositivo.
