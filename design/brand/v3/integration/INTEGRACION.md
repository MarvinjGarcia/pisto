# Integración en money-manager

## 1. Adoptar la marca base D1

1. Copiar la carpeta v3 de este paquete a money-manager/design/brand/v3.
2. En tools/brand/build.mjs cambiar únicamente `const KIT = 'design/brand/v2';` por `const KIT = 'design/brand/v3';`.
3. Desde la raíz del proyecto ejecutar:

```powershell
npm run brand
npm run brand:check
```

El generador actual toma el primer y único path de masters/wordmark-ink.svg e isotype-ink.svg. Estos maestros están aplanados y solo usan M, Q, L y Z, compatibles con el lector que ya tiene el proyecto. Actualiza las constantes Dart/TypeScript, los iconos Android/web y las marcas monocromas del arranque.

Este procedimiento se probó en una copia aislada del proyecto. No mezclar los SVG multicolor de temporada con el lector de una sola tinta: ese lector solo toma el primer path.

## 2. Marca con temporadas dentro de Flutter

Copiar ambos archivos de integration/flutter/ a apps/mobile/lib/core/brand/. No se necesita registrar nuevos assets ni añadir flutter_svg; el componente pinta los vectores directamente.

```dart
import 'core/brand/pisto_brand_v3.dart';

PistoBrandV3(
  height: 32,
  season: brandSeasonFromId(themeController.season?.id),
)

PistoBrandV3(
  height: 96,
  isotype: true,
  season: brandSeasonFromId(themeController.season?.id),
)
```

Usar la temporada **resuelta** (`themeController.season?.id`), no seasonSetting, que puede ser auto o none. Los IDs coinciden con los actuales tokens: patrio, navidad y verano; null significa base. No se cambian fechas del calendario ni preferencias guardadas.

El color base se obtiene de Theme.of(context).colorScheme.onSurface. Puede pasarse color explícito en superficies invertidas. Los accesorios mantienen sus colores y el tamaño del widget no salta al cambiar de temporada.

PistoLogo sigue disponible tras cambiar el kit base. Sustituirlo por PistoBrandV3 solo en las superficies donde se deseen accesorios. En favicons diminutos o espacios de poco contraste conviene usar el D1 base.

## 3. Splash y movimiento

Para mantener la animación actual de PistoBrandIntro, cambiar su marca interior por PistoBrandV3 y pasar la temporada resuelta. Conservar su lógica de carga y de navegación.

Como alternativa, PistoV3SplashMark incluye una entrada breve de opacidad y escala. Respeta MediaQuery.disableAnimations y no tiene temporizadores que bloqueen el acceso. Usar una sola animación de entrada: no apilarla con la animación exterior del splash actual.

El splash nativo de Android generado por tools/brand/build.mjs conserva la p monocroma. El splash Flutter puede mostrar el accesorio completo. Esto evita que un lector monocromo descarte las capas de color.

## 4. Vue/web

Copiar integration/web/PistoLogoV3.vue y brand-v3.generated.ts juntos a una carpeta del frontend. Ajustar únicamente el import del componente donde se use.

```vue
<PistoLogoV3 :height="32" :season="resolvedSeasonId" />
<PistoLogoV3 :height="96" isotype :season="resolvedSeasonId" />
```

resolvedSeasonId tiene los mismos valores patrio/navidad/verano o null. currentColor pinta las letras con el color de su contexto; los accesorios llevan sus colores fijos. No pasar directamente un SVG multicolor por un componente que reemplace todos sus fill por currentColor.

El generador actual instala los favicons base. Para una elección por despliegue, los archivos de seasons/<id>/web/ tienen nombres equivalentes. Para cambiar dinámicamente los favicons hace falta seleccionar sus rutas en la web, conservando el base en 16/24 px.

## 5. Icono de launcher Android

La adopción base del paso 1 ya copia los recursos correctos. Las carpetas seasons/<id>/android/ incluyen también foreground, fondo, monocromo, adaptativos y PNG legacy; se pueden seleccionar estáticamente por compilación copiando esa familia completa.

Para cambiarlo en tiempo de ejecución desde Apariencia se necesitan activity-alias nativos con nombres y recursos distintos, más un puente de Flutter para habilitar un alias y deshabilitar el anterior. No copiar los tres foreground con el mismo nombre al mismo res: se sobrescribirían. El selector actual de temas no cambia por sí solo el icono instalado del teléfono.

Este paquete entrega las cuatro familias de recursos y los IDs; no añade aliases ni modifica MainActivity o AndroidManifest.xml. El proyecto actual usa com.marvinjgarcia.money_manager.MainActivity y FlutterFragmentActivity: conservar esa clase al implementar el puente.

## 6. Verificación después de integrar

- Ejecutar brand:check para la marca base.
- Ejecutar los tests de marca del móvil y las comprobaciones del frontend.
- Revisar marca clara/oscura en Papel, Grafito y Bosque y cambiar manualmente las tres temporadas.
- Revisar icono con máscara redonda y cuadrada en un launcher real. Los XML de este paquete se pueden compilar sin que eso sustituya la revisión en un dispositivo.
- Revisar que el splash no retrase la navegación y que el movimiento reducido muestre la marca estática.

Los tests incluidos se pueden ejecutar desde apps/mobile con Flutter apuntando al archivo absoluto tests/brand_widget_test.dart de este paquete. El test web usa las dependencias ya presentes en el proyecto: `node tests/verify-web.cjs <ruta-a-money-manager>`.
