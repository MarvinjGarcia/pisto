# Desbloqueo biométrico (Android)

Opción en Más → Configuración → Seguridad, desactivada inicialmente.
Se activa/desactiva después de una verificación biométrica satisfactoria.
La preferencia se guarda en almacenamiento seguro por cuenta y dispositivo.

Con una sesión guardada y la opción activa, Pisto bloquea el contenido al abrir.
Al pasar a segundo plano (`hidden`/`paused`) oculta el contenido inmediatamente
para proteger la vista de aplicaciones recientes, pero no vuelve a pedir la
huella si se regresa antes de cinco minutos. Después de ese tiempo sí exige una
nueva verificación. Bajar la barra de notificaciones (`inactive`) no vuelve a
bloquear. Un inicio de sesión exitoso
con contraseña permite entrar directamente, sin una segunda verificación;
la preferencia biométrica se conserva para el siguiente acceso.
La pantalla protege también rutas y hojas
abiertas; no borra formularios ni cierra la sesión al cancelar la biometría.
El botón Desbloquear invoca el diálogo del sistema; no se relanza sin permiso.

La huella usada para desbloquear Pisto permite también abrir el primer espacio
protegido durante los siguientes 30 segundos, sin un segundo diálogo. Si ese
espacio ya estaba seleccionado, se desbloquea junto con la app. La autorización
se consume una sola vez, vive únicamente en memoria y se descarta al pasar a
segundo plano o cambiar de sesión. Cambiar después a otro espacio protegido
requiere una nueva verificación. El acceso con contraseña, el regreso dentro
de la tolerancia de cinco minutos y las verificaciones de configuración no
generan esta autorización; cambiar la protección siempre exige verificar de nuevo.

Si no hay biometría disponible o el sistema la bloqueó, «Volver a iniciar sesión»
cierra la sesión local antes de desactivar esta preferencia. Se requiere después
la contraseña de Supabase. Si falla el cierre de sesión, no se retira el bloqueo.
Puede volver a activarse desde Configuración después del acceso con contraseña.

Esto es un bloqueo local de interfaz, no autenticación del backend ni cifrado
biométrico del token. La sesión sigue en FlutterSecureStorage y las operaciones
requieren un token válido de Supabase. Cualquier biometría registrada en el
teléfono puede desbloquear la app; Pisto no recoge huellas ni rostros.

Integración oficial: https://pub.dev/packages/local_auth y
https://pub.dev/packages/local_auth_android. Se configura FragmentActivity,
USE_BIOMETRIC y temas AppCompat. En iOS, `Info.plist` declara el permiso de Face ID;
falta la verificación física.

Verificación física pendiente: activación, cancelar, desbloquear, cambiar a otra
app con un formulario abierto, regresar, reiniciar Pisto, cerrar sesión y entrar
con otra cuenta, biometría bloqueada/no disponible y recuperación de contraseña.
Requiere recompilación y nueva APK; hot reload no registra plugins nativos.
