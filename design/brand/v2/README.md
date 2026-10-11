# Pisto · kit de identidad v2

Preparado el 10 de octubre de 2026. ~~No integrado en la app ni en la web~~ — **integrado el
10 de octubre de 2026** con `npm run brand` (ver `design/README.md`). El resto de este texto es el del kit original.

Dirección elegida: palabra **pisto** en minúsculas, letras compactas y redondeadas,
con muesca semicircular en la parte superior derecha de la **o**. El isotipo es
la **p simple de la opción A**, extraída de los mismos contornos del logotipo,
sin muesca, bolsillo ni símbolos adicionales. El logotipo completo no cambió.
La derivación para iconos se presenta en `preview/identity-overview.png`.

## Contenido

| Carpeta | Recursos |
| --- | --- |
| `masters/` | Logotipo e isotipo SVG en tinta, claro, negro y blanco; icono de app oscuro/claro. |
| `png/` | Logotipo transparente de 1500 px de ancho e isotipo transparente de 1024 × 1024. |
| `web/` | Logo claro/oscuro, favicon SVG/ICO, PNG de 16/32/48/180/192/512 px, iconos maskable y tarjeta social de 1200 × 630. |
| `android/` | Icono 1024, ficha 512, gráfico de ficha 1024 × 500, iconos legacy por densidad, capas adaptativas SVG/PNG/XML y versión monocromática. |
| `preview/` | Vistas claras/oscuras y conjunto de identidad para revisión. Esquinas redondeadas solo en la vista de ejemplo. |
| `source/` | Boceto aprobado original y geometría trazada, como procedencia. No incorporar el boceto grande como asset de la app. |

`manifest.json` registra tamaños, transparencia, hashes y procedencia de los
recursos generados. `qa.json` contiene comprobaciones automatizadas del kit.

## Reglas de uso

- **Tinta:** `#1C1914`. **Papel:** `#F6F2EA`. **Claro sobre oscuro:** `#F3EEE4`.
- Fondo oscuro de referencia: `#14110D`. El amarillo caléndula es color de acción
  de la interfaz, no el color del logo. No usar índigo/violeta para esta identidad.
- Usar el logotipo en cabeceras amplias, acceso y presentación de marca. Usar el
  isotipo para favicon, icono de app y superficies pequeñas; no meter toda la
  palabra en un cuadrado diminuto.
- Mantener proporciones y orientación de la muesca de la o del logotipo. La p no lleva muesca. No estirar, inclinar ni añadir
  sombras, trazos, monedas, bolsillos o `mg` al arte elegido.
- Margen libre sugerido: al menos un cuarto de la altura del cuerpo de la o.
  No recortar los márgenes incorporados a las exportaciones.
- Logotipo: ancho mínimo recomendado 100 px; isotipo aislado: 24 px. En favicon
  de 16 px se usa la p simple: se conserva la silueta y el contraste;
  las curvas tienen menos detalle que a 512 px.
- El lema (hoy «Tu pisto, en orden»; antes «Mi dinero, Gestionado y Organizado») puede componerse **como texto real
  aparte** en la interfaz. No está incrustado en el icono ni en estos másteres.
- Las variantes blanco/negro son para situaciones que exijan monocromo; elegir
  el fondo con contraste suficiente. No superponer sobre fotos sin fondo uniforme.

## Android: preparación, no instalación

Capas en lienzo de 108 dp, isotipo centrado de 52 dp de altura, ajustado para
mantener todo el trazado dentro del círculo seguro de 66 dp. Fondo y primer plano
separados; sin máscara ni esquinas horneadas. El launcher aplica la máscara.
Se incluye capa monocromática para iconos temáticos.

Cuando se apruebe integrar:

1. Copiar `pisto_foreground.xml`, `pisto_monochrome.xml` y `pisto_background.xml`
   a `res/drawable/`.
2. El archivo `pisto_adaptive_api26.xml` se copia como `ic_launcher.xml` en
   `res/mipmap-anydpi-v26/`. API 33 usa `pisto_adaptive_api33.xml` como
   `res/mipmap-anydpi-v33/ic_launcher.xml`.
3. Los PNG legacy se copian a `res/mipmap-<densidad>/ic_launcher.png`.
4. Revisar la compilación e iconos con máscaras circular/cuadrada/redondeada en
   Android. Los XML están preparados y son válidos sintácticamente, pero todavía
   **no han pasado por el compilador Android ni por un launcher real**.

Ficha: usar `store-icon-512.png` sin aplicar esquinas manualmente. El gráfico de
ficha es solo un arte de marca preparado, no una ficha de tienda publicada.

Referencia: [iconos adaptativos de Android](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive).

## Web: preparación, no instalación

SVG para el logo; PNG/ICO/SVG para favicons. `icon-180.png` sirve como Apple touch
icon (esto no equivale a preparar una app iOS). Los tamaños 192/512 se incluyen
tanto normales como maskable. `manifest-icons.json` es un fragmento de referencia:
sus rutas `/brand/` solo funcionarán tras copiar los recursos allí. **No es un
manifest PWA completo y no convierte la web en una PWA.**

Referencia: [zona segura de iconos maskable](https://web.dev/articles/maskable-icon).

## Procedencia y límites

El origen es el preview de IA elegido en esta conversación, archivado en
`source/approved-preview.png`. Se segmentó la tinta, se trazaron sus contornos y
se suavizaron con curvas cuadráticas. **La vectorización es una aproximación del
boceto aprobado**, no el archivo vectorial original de una tipografía identificada.
Todas las exportaciones posteriores salen de los mismos contornos, no de nuevas
generaciones independientes. La conversión elimina textura y fondo del boceto.

Los logos SVG contienen trazados, no fuentes, bitmaps incrustados ni scripts.
No se entrega una fuente tipográfica: la familia de texto de la interfaz sigue
siendo una decisión aparte. No se han realizado comprobaciones jurídicas de
marca ni se garantiza exclusividad del símbolo.

## Regeneración

`build-kit.cjs` y `validate-kit.cjs` usan Node y sharp. Este entorno dispone de
sharp en el runtime de trabajo; no se añadió ninguna dependencia al proyecto.
Pasar como argumentos la carpeta que contiene sharp y el PNG aprobado:

```powershell
node build-kit.cjs <carpeta-node_modules> <preview-aprobado.png>
node validate-kit.cjs <carpeta-node_modules>
```

Conservar v1 como historial. Este kit v2 reemplaza la o aislada por la p simple
en todos los iconos, sin cambiar los cuatro másteres del logotipo completo.
Los iconos planos usan una altura de símbolo del 60 % del lienzo, como la opción A.
Las capas adaptativas tienen su propio margen seguro. No mezclar revisiones.
