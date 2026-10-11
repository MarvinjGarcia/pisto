# ADR 0004: Nombre de la aplicación (Pisto)

- Estado: aceptada, **sujeta a comprobaciones de disponibilidad** (ver Condiciones)
- Fecha: 2026-10-09

## Contexto

La app necesita un nombre propio: «Money Manager» es el nombre genérico de la app que reemplaza, y la
primera ronda de candidatos (Margen, Monto, Pauta, Cuadra, Libreta) no convenció por ser palabras
comunes. Una segunda ronda y una idea de acrónimo («Migo», inviable por existir una app con ese nombre
y una fintech homónima) condujeron a **Pisto**. Detalle y comprobaciones en
[naming.md](../ux/naming.md) y [pisto-board.html](../ux/pisto-board.html).

## Decisión

1. **Nombre**: **Pisto**. «Pisto» significa *dinero* en El Salvador, Guatemala, Honduras y Nicaragua
   (acepción registrada por la RAE).
2. **Título en las tiendas**: «Pisto: control de gastos». **Lema**: «Mi dinero, Gestionado y Organizado»,
   usado como subtítulo, en la pantalla de inicio y en «Acerca de». *(Cambiado el 2026-10-11 a «Tu pisto,
   en orden»: ver la última actualización.)*
3. **Iniciales del autor (M y G)**: no van en el nombre. Se llevan en el lema (primeras letras de «Mi» y
   «Gestionado») y en una **marca de ceca «mg»** discreta dentro del logo grande.
4. **Marca visual**: color Tinta (monocromo cálido). *Superada el 2026-10-10 por el kit de identidad v1
   (ver «Actualización» abajo):* la «p» con moneda y la marca «mg» se descartaron.
   Propuesta original: icono «p» con moneda, logotipo con la «o» como moneda. *(Los iconos acabaron
   siendo una «p» simple, sin moneda: ver la actualización del kit v2.)*
5. **`applicationId`**: **pendiente**; se fija al final de la fase 10.1 y es **permanente** tras publicar.
   Propuesta de partida: `com.marvinjgarcia.pisto`, que reutiliza el espacio de nombres actual y no
   depende de un dominio ajeno (`pisto.com` y `pisto.app` ya están registrados por terceros).

## Actualización 2026-10-10: logotipo elegido

Se eligió y vectorizó el kit **pisto-brand-kit v1** (copiado a `design/brand/v1`, con su procedencia en
`design/brand/v1/README.md`): la palabra **pisto** en minúsculas, redondeada, con una **muesca
semicircular en la «o»**; el **isotipo** es esa misma «o». Tinta `#1C1914`, papel `#F6F2EA`, claro sobre
oscuro `#F3EEE4`. El lema va como texto real, no dentro del arte. Consecuencias:

- Las iniciales M y G ya no se llevan en una marca «mg» sino solo en el lema.
- El amarillo caléndula sigue siendo color de acción de la interfaz, nunca del logo.
- El kit advierte que el vector es una **aproximación trazada** del boceto aprobado (no el archivo de
  una tipografía) y que **no se ha hecho ninguna comprobación jurídica de marca**.

## Actualización 2026-10-10 (tarde): kit v2, el isotipo pasa a ser la «p»

Se adoptó el kit **v2** (`design/brand/v2`; v1 queda como historial). **El logotipo no cambió** (los cuatro
másteres del logotipo son idénticos a los de v1: «pisto» con la muesca en la «o»). Cambia el **isotipo**: de
la «o» a la **«p» simple** del logotipo, sin muesca, bolsillo ni símbolos añadidos. Se usa en el icono de la
app (capas adaptativas y monocromática de Android), la pantalla de arranque, los favicons de la web, la
tarjeta de celebración del primer movimiento y toda superficie pequeña; el logotipo completo sigue en
cabeceras y acceso. Se adoptó con `npm run brand`, que además copia los iconos de Android y los favicons
de la web y vigila que no se desvíen del kit.

## Actualización 2026-10-11: nuevo lema

El lema «Mi dinero, Gestionado y Organizado» existía para llevar las iniciales del autor (**M** y **G**), de
cuando la idea era llamarla «Migo» (inviable, ver Contexto). Con el nombre **Pisto** ese juego ya no se
nota, el lema suena a eslogan genérico y no usa la palabra que le da carácter al producto. Pasa a ser
**«Tu pisto, en orden»**:

- usa el propio nombre y la palabra local para dinero, así que se entiende y se recuerda a la vez;
- dice lo que hace la app (ordenar) en cuatro palabras, sin adjetivos;
- es corto: cabe como subtítulo de ficha de tienda, bajo el logotipo del acceso y en el pie de la web;
- acompaña al titular de la landing («Sabe a dónde se va tu pisto.») sin repetirlo.

Va como texto real: constante `pistoTagline` en la app (`core/brand/tagline.dart`) y `tagline` en la web
(`lib/brand.ts`); cambiarlo es tocar un solo sitio por plataforma. Las iniciales M y G dejan de llevarse
en ninguna parte; los documentos de nombres ([naming.md](../ux/naming.md) y los tableros HTML) conservan
la idea original como historial.

## Condiciones

*Actualización 2026-10-09: la app es de uso personal por ahora y la publicación en tiendas está
pospuesta, así que estas comprobaciones **no bloquean** el trabajo; se exigen antes de publicar. El
`applicationId` actual se mantiene mientras tanto.*

Antes de generar la ficha de una tienda, el autor comprueba que:

- no existe otra app llamada «Pisto» en Google Play ni en App Store (con y sin «gastos» o «finanzas»);
- una búsqueda de marca básica (oficina de propiedad intelectual de Honduras y base mundial de la OMPI)
  no revela una marca registrada en finanzas;
- el nombre no está reservado en Play Console.

Si algo falla, se reabre la lista de [naming.md](../ux/naming.md) y este ADR se sustituye.

## Consecuencias

- **Riesgo de comprensión fuera de Centroamérica**: en México «pisto» es una bebida alcohólica y en
  España un guiso. El título «Pisto: control de gastos» y el subtítulo reducen el riesgo; si la app se
  publica en otras regiones, valorar una ficha localizada.
- Los dominios exactos no están disponibles. Sin registro en la consulta del 2026-10-09: `usepisto.app`,
  `getpisto.app`, `usepisto.com`, `pisto.money` y `pisto.finance` (confirmar en un registrador). Para
  empezar basta un subdominio; el dominio propio se necesita para la política de privacidad y la página
  de eliminación de cuenta (hito 11).
- Todas las referencias al nombre en código, documentación, etiqueta de Android (`android:label`) y
  textos «Money Manager» se actualizan en la fase 10.1.
