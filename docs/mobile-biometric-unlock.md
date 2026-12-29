# Bloqueo de la app

Opción en Más → Seguridad, desactivada inicialmente: el botón **Bloquear con huella o PIN** de la tarjeta
del escudo (en iPhone, «Bloquear con Face ID»). Ya bloqueada, ahí mismo se elige cuánto se puede estar fuera
y se quita.
Se activa y se desactiva después de confirmar la identidad con la huella, el rostro o el PIN,
patrón o contraseña del teléfono (`biometricOnly: false`): sirve también en un teléfono sin lector.
La preferencia se guarda en almacenamiento seguro por cuenta y dispositivo.

**Al abrir.** Con una sesión guardada y la opción activa, Pisto bloquea el contenido y abre sola la
ventana del sistema, una vez por bloqueo (`BiometricLock.takePrompt`). Si se cierra, espera al botón
«Desbloquear»: no se insiste. Si la cerró el sistema (una llamada, el botón de encendido), se vuelve a
pedir al regresar. Nunca se pide con la app atrás. El texto aparece cuando el logotipo de la entrada ya
está en su sitio (`_AfterIntro`). Un inicio de sesión con contraseña entra directo y conserva la opción.

**Al volver.** Se elige cuánto se puede estar fuera: al salir, 1, 5 (por defecto) o 15 minutos. Se guarda
por cuenta en `pisto.biometric.grace.<usuario>` y rige también para los espacios protegidos. Bajar la barra
de notificaciones (`inactive`) no bloquea. En Android 10 o anterior el PIN es otra pantalla y la app pasa
atrás mientras se escribe: la respuesta se guarda en memoria y abre al volver, hasta 30 segundos después.
La pantalla protege también rutas y hojas abiertas; no borra formularios.

**La pantalla Seguridad** (`features/settings/security_screen.dart`), de arriba abajo:

1. `ShieldCard`: el escudo dice «Pisto está protegida», «Protegida en parte» (sin bloqueo, pero con espacios
   protegidos) o «Pisto está abierta». El resumen de Más cuenta también los espacios protegidos.
2. `ExposureSection`, «Qué se ve sin querer»: tres pantallitas que enseñan lo que se ve ahora y se tapan al
   tocarlas. **Recientes** refleja si está tapada de verdad (`RecentsCover.covered`): con el bloqueo va
   incluida y no se toca; dentro de un espacio protegido dice «Tapada aquí» y por qué. **Saldos** e
   **Importes** cambian solo en el espacio abierto, que se nombra; si en otro se ve distinto, sale «Usar igual
   en todos mis espacios» (`PrivacyController.useIn`).
3. `ProtectedSpaces`: cada espacio con su candado. Cambiarlo pide confirmar la identidad.
4. `AccessSection`, «Tu acceso»: cambiar la contraseña (la misma hoja de Mi perfil) y cerrar la sesión en los
   demás teléfonos y navegadores (`AuthGateway.signOutOthers`, Supabase con `SignOutScope.others`). Antes se
   renueva el permiso si caducó, porque con uno caducado Supabase no cierra nada y no avisa. En los otros
   teléfonos se nota cuando les toca renovar el suyo, no en el acto.

**Cómo se nombra.** `core/auth/phone_unlock.dart` dice «tu huella o el PIN del teléfono» en Android y «Face ID
o el código del teléfono» en iPhone («Touch ID» si es lo que tiene), con su icono. Ningún texto lo escribe a
mano.

**En las apps recientes.** `core/auth/recents_cover.dart` decide si se tapa y lo hace el sistema, no
Flutter: al pasar atrás ya no se pinta ningún cuadro, así que una pantalla puesta entonces llega tarde.
Se tapa siempre con el bloqueo activado o con un espacio protegido a la vista; sin ninguno de los dos, si
se eligió en Seguridad (`pisto.recentsCover`, en este teléfono). Canal `pisto/recents`:

- Android 13 o posterior: `setRecentsScreenshotEnabled(false)` para la miniatura.
- Android anterior: `FLAG_SECURE`, que además impide las capturas de pantalla; la app lo dice.
- En todos los Android, una vista con el icono al perder el foco o pausarse: al abrir las recientes desde
  la propia app el sistema enseña la ventana en vivo, no la miniatura. En pantalla dividida no se pone al
  perder el foco.
- iPhone: una vista con el icono en `willResignActive`, que se quita en `didBecomeActive`.

La huella usada para desbloquear Pisto permite también abrir el primer espacio
protegido durante los siguientes 30 segundos, sin un segundo diálogo. Si ese
espacio ya estaba seleccionado, se desbloquea junto con la app. La autorización
se consume una sola vez, vive únicamente en memoria y se descarta al pasar a
segundo plano o cambiar de sesión. Cambiar después a otro espacio protegido
requiere una nueva verificación. El acceso con contraseña, el regreso dentro
del tiempo elegido y las verificaciones de configuración no
generan esta autorización; cambiar la protección siempre exige verificar de nuevo.

«Volver a iniciar sesión» pregunta antes, en la misma pantalla: dice que se entra otra vez con correo y
contraseña y que el bloqueo queda apagado. Cierra la sesión local antes de desactivar la preferencia; si
falla el cierre de sesión, no se retira el bloqueo. Se vuelve a activar en Seguridad.

Cada problema (`LockIssue`) se explica con las palabras de cada pantalla, y el de Seguridad se olvida al
volver a entrar.

Esto es un bloqueo local de interfaz, no autenticación del backend ni cifrado
biométrico del token. La sesión sigue en FlutterSecureStorage y las operaciones
requieren un token válido de Supabase. Cualquier biometría registrada en el
teléfono puede desbloquear la app; Pisto no recoge huellas ni rostros.

Integración oficial: https://pub.dev/packages/local_auth y
https://pub.dev/packages/local_auth_android. Se configura FragmentActivity,
USE_BIOMETRIC y temas AppCompat. En iOS, `Info.plist` declara el permiso de Face ID.

Verificación física pendiente: activar, cancelar, desbloquear con huella y con PIN, cambiar a otra app con
un formulario abierto y volver, abrir las apps recientes desde Pisto y desde el inicio, reiniciar Pisto,
cerrar sesión y entrar con otra cuenta, demasiados intentos y recuperación de contraseña. Requiere
recompilar y una APK nueva; hot reload no registra el código nativo.
