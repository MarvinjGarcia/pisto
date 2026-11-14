# Pisto · paquete de marca v3

**Selección cerrada:** D1 como marca base; bandera envolvente para septiembre patrio; cinta y lazo de regalo para Navidad; lentes de sol para verano y Semana Santa.

Preparado el 14 de noviembre de 2026 para integrar en el proyecto money-manager. Este paquete no ha cambiado la app ni el kit v2 instalado.

## Entrega

| Carpeta | Contenido |
| --- | --- |
| masters/ | D1: nombre, p y app icon; tinta, claro, negro y blanco. SVG editables con trazados, sin fuentes ni bitmaps incrustados. |
| png/ | Nombre transparente de 2048 px de ancho; p transparente de 1024 px. |
| android/ | Foreground de 108 dp, fondo separado, monocromo, XML adaptativo API 26/33, iconos legacy, 512 y 1024 px. |
| web/ | SVG, ICO, Apple touch icon de 180 px, favicon, PNG y maskable; tarjeta social. |
| seasons/patrio/ | Bandera envolvente, con las mismas familias de exportaciones. |
| seasons/navidad/ | Regalo con lazo, con las mismas familias de exportaciones. |
| seasons/verano/ | Lentes de sol, con las mismas familias de exportaciones. |
| themes/ y seasons/*/themes/ | Nombre y p para Papel, Grafito y Bosque, claro y oscuro. |
| splash/ y seasons/*/splash/ | Marca sin recuadro, fondo transparente, SVG y PNG. |
| seasons/*/layers/ | Accesorios separados: cinta/lazo, pliegues, franjas, lentes, marco y reflejos. |
| integration/ | Datos vectoriales, componente Flutter, componente Vue y guía del proyecto. |
| preview/ | Vistas de los cuatro diseños y revisión de tamaños. |
| source/ | Maestro y geometría; previews aprobados como procedencia. |

## Reglas de identidad

La p del nombre, del icono y del splash es **un único trazado D1**. Se conservan las curvas, la muesca de la o y el punto circular de la i. Las temporadas elegidas intervienen la p; no usan los símbolos pequeños de la primera exploración.

El maestro base es una tinta. Los accesorios tienen sus propios colores, conservados al cambiar de tema. En Flutter el color base se toma de onSurface; en Vue se usa currentColor. No colorear la marca con el color de acción del tema.

Los PNG de icono son cuadrados y opacos, sin esquinas grabadas. Android y el launcher aplican la máscara. En vistas de presentación se muestra una máscara redondeada solo como ejemplo.

## Tamaños pequeños

- 16 y 24 px: p base limpia para todas las temporadas.
- 32 px o más: accesorios según el recurso exportado; revisar el contexto de uso antes de elegir el tamaño.
- Android legacy de 48 px o más: temporada completa.
- Icono temático monocromo de Android: p base. Así no se convierte la bandera o los lentes en una masa rellena al eliminar el color.

Los cinco motivos estelares de la bandera se leen en los originales grandes; en tamaños pequeños se conserva la banda general. Las letras nunca se sustituyen por una ilustración diferente.

## Qué está listo y qué no se instala

Los archivos están exportados para integración; la marca base es compatible con tools/brand/build.mjs. Los componentes incluidos permiten pintar las temporadas dentro de Flutter y Vue sin dependencias nuevas de imágenes o SVG.

La integración de código, el selector de iconos nativos por activity-alias y su puente de Flutter, los cambios de ficha de tienda y el despliegue se hacen en el proyecto. Este ZIP no los activa. La animación de entrada incluida es opcional y no retrasa la navegación.

Leer **integration/INTEGRACION.md** antes de copiar los archivos. No reemplazar PNG desde las láminas de preview ni usar los bocetos grandes como recursos de la app.

## Procedencia del dibujo

El maestro D1 procede del refinamiento elegido en esta conversación. Sus contornos compartidos se mantienen; la i y el espaciado son los de D1. El punto circular se aproxima con 16 segmentos cuadráticos para conservar la compatibilidad del lector M/Q/L/Z existente.

Los accesorios se vectorizaron y limpiaron a partir de los tres previews aprobados: colores planos, capas separadas y fondo eliminado. La franja blanca de la bandera se reconstruyó con curvas limpias; las variaciones tonales de las imágenes se redujeron a planos de color. Son una reconstrucción controlada de los bocetos, no los vectores originales de una fuente o de ImageGen.

## Regeneración y comprobación

Requiere Node y sharp. build-kit.cjs busca sharp local y, en este equipo, también admite el runtime ya instalado. La fuente de regeneración es source/geometry.json; no vuelve a generar imágenes con IA.

```powershell
node build-kit.cjs
node validate-kit.cjs
```

qa.json registra las comprobaciones y manifest.json los archivos y sus hashes. VALIDACION.md resume los ensayos realizados y sus límites.
