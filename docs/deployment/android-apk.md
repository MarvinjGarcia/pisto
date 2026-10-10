# APK de pruebas con backend publicado

La APK usa `https://pisto-api.onrender.com/api/v1` y el Supabase personal.
Solo lleva URL y clave pública de Supabase. Las pruebas operan sobre datos reales:
crear un espacio independiente «Pruebas Android» antes de probar altas y borrados.

## Firma

La firma release se configura con `apps/mobile/android/key.properties` (ignorado).
No se usa la clave debug como sustituto. F5 continúa funcionando en modo debug.
En este equipo, el keystore y una copia de las propiedades están fuera del repo:
`C:/PROJECTS/MM/private/pisto-signing/`. No publicar ni compartir esa carpeta.
Respaldar ambos archivos en almacenamiento privado protegido; perder la clave
impide actualizar las instalaciones firmadas con ella.

## Compilar

Desde la raíz del repositorio:

```powershell
node tools/prepare-mobile-release.mjs
cd apps/mobile
flutter build apk --release --dart-define-from-file=dart-defines.release.json
```

El generador usa exclusivamente las variables públicas de mobile/web; nunca
lee el `.env` del backend. No cambia la configuración debug.
Salida: `apps/mobile/build/app/outputs/flutter-apk/app-release.apk`.
Es una APK universal para evitar tener que elegir arquitectura del teléfono.

Para crear una firma por primera vez, usar `tools/prepare-android-signing.mjs`
con la ruta de `keytool` y un directorio privado fuera del repositorio.
No regenerar la firma para cada compilación ni sobrescribir una firma existente.

## Instalar y probar

Transferir únicamente la APK al teléfono y abrirla; permitir la instalación
desde esa aplicación cuando Android lo solicite. No transferir claves de firma.
Si existe una versión firmada con debug, Android no permite actualizarla con
esta firma: desinstalar la anterior implica perder su sesión/configuración local,
no los datos guardados en Supabase. No hacerlo automáticamente.

Usar la cuenta existente. Verificar acceso y lectura; después probar CRUD en
el espacio de pruebas. Render puede tardar cerca de un minuto en despertar.
Para futuras actualizaciones conservar applicationId y firma, e incrementar
el número de build (`--build-number=2`, luego 3, etc.).

Referencia: [Flutter Android release](https://docs.flutter.dev/deployment/android).
