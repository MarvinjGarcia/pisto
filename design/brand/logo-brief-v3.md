# Pisto · brief para el logo v3

Guía para crear el logo nuevo con otra IA de imágenes. Al terminar, se trae el resultado aquí y se
arma el kit `design/brand/v3`, igual que el v2 (vector, iconos de Android y web, arranque).

## 1. Qué hay hoy (v2)

- **Logotipo:** «pisto» en minúsculas. Letras gruesas, compactas y de puntas redondas. La «o» tiene
  una muesca semicircular arriba a la derecha.
- **Ícono de app:** la «p» sola, en papel sobre tinta.
- **Colores de marca:** tinta `#1C1914`, papel `#F6F2EA`, claro sobre oscuro `#F3EEE4`, fondo oscuro
  `#14110D`.
- **Tipografía de la interfaz:** Figtree. El logo no tiene que usarla; es dibujo propio.

## 2. Qué se busca en el v3

- Que siga diciendo **pisto**, en minúsculas.
- Que el ícono siga siendo una **P**, sacada de las mismas letras del logotipo, no dibujada aparte.
- Más carácter y más acabado que el v2, que salió de un boceto trazado a mano. Puede evolucionar la
  forma, siempre que se reconozca la misma familia: cálida, redonda y con peso.
- Que funcione con los temas y las temporadas sin rediseñar nada (ver §4).

### Lo que no queremos

- Degradados, brillos, 3D, sombras largas o efecto vidrio.
- Índigo o violeta, ni el típico look de «app hecha con IA».
- Clichés de finanzas: monedas, billetes, «$», carteras, gráficas que suben, alcancías, escudos de
  banco.
- Más de un color en el logo maestro.
- Letras finas o detalles que desaparezcan a 16 px.

## 3. Personalidad

«Pisto» es como se le dice al dinero en Honduras y Centroamérica. La app es de finanzas personales
y la moneda es el lempira (L). El lema es «Tu pisto, en orden».

Tono: cercano, de casa, ordenado y tranquilo. Lo contrario de un banco frío. Se piensa en papel
cálido y tinta, no en neón.

## 4. Cómo soporta los temas y las temporadas

Este es el punto clave para no hacer el trabajo dos veces.

### El logo maestro es de una sola tinta

Cada tema solo cambia qué tinta va sobre qué fondo. Esa parte la hago yo en código; no hace falta
pedirle versiones de color a la IA.

| Tema    | Claro: tinta sobre fondo | Oscuro: tinta sobre fondo |
| ------- | ------------------------ | ------------------------- |
| Papel   | `#1C1914` sobre `#F6F2EA` | `#F3EEE4` sobre `#14110D` |
| Grafito | `#16191E` sobre `#F2F3F5` | `#EDEFF2` sobre `#0F1114` |
| Bosque  | `#13201A` sobre `#EEF2EC` | `#E8EFE9` sobre `#0E1612` |

El color de acción de cada tema no se usa en el logo; queda solo para la interfaz.

### Las temporadas no redibujan el logo

Cada temporada llena siempre el mismo hueco del logo con un detalle pequeño:

- **En el logotipo,** el hueco es **el punto de la «i»**, que se convierte en el símbolo de la
  temporada.
- **En el ícono «P»,** el hueco es **una marquita arriba a la derecha de la panza de la P**. Es el
  mismo lugar que la muesca de la «o», así se conecta con el logotipo.

| Temporada               | Símbolo                                                                 | Color     |
| ----------------------- | ----------------------------------------------------------------------- | --------- |
| Septiembre patrio       | Cinco estrellitas en X, como en la bandera de Honduras. En el ícono basta una franja turquesa-blanco-turquesa. | `#22B8D6` |
| Navidad                 | Estrella de cuatro o cinco puntas.                                      | `#E2B341` |
| Semana Santa y verano   | Sol: un círculo con rayos cortos.                                       | `#FF8A6B` |

Cada símbolo tiene una silueta distinta (cruz de puntos, estrella, sol), así no se confunden aunque
se vean en gris. Más adelante se pueden añadir temporadas con el mismo hueco.

## 5. Qué herramienta usar

- **Recraft:** la mejor opción para logos, porque exporta SVG (vector), que es lo que necesito para
  el kit. Si puedes usar solo una, usa esta.
- **Ideogram:** escribe texto exacto mejor que casi todas. Sirve para explorar el logotipo.
- **ChatGPT (imágenes):** cómoda para iterar conversando. Pega primero el bloque de contexto.
- **Midjourney:** no sirve aquí. Deforma las letras.

Los prompts van en inglés porque estos modelos responden mejor así. La palabra «pisto» se escribe
igual.

## 6. Prompts, en orden

### Paso 0: contexto (solo para herramientas de chat como ChatGPT)

```text
I'm designing the logo for "pisto", a personal finance mobile app from Honduras. "Pisto" is
Central American slang for money; the tagline is "Tu pisto, en orden" (your money, in order).
Brand personality: warm, homey, calm and tidy — the opposite of a cold bank. Visual world: warm
paper and ink. Brand colors: ink #1C1914 on paper #F6F2EA. The wordmark is always lowercase
"pisto". The app icon is the letter "p" taken from the same wordmark. The master logo must be a
single flat color, no gradients, no 3D, no shadows, no indigo or violet, and no finance clichés
(coins, bills, dollar signs, wallets, rising charts, piggy banks). It must stay legible at 16 px.
Later there will be seasonal variants that only replace the dot of the "i" (and a small mark on
the icon) with a seasonal symbol, so the dot of the "i" should be a clean, separate shape.
Reply only with images unless I ask for text.
```

### Paso 1: explorar el logotipo

```text
Logo wordmark, the word "pisto" in lowercase, exactly these five letters: p i s t o.
Custom heavy rounded sans-serif lettering, compact and friendly, soft rounded terminals,
generous counters, tight but even letter spacing. The dot of the "i" is a clean separate
circle. Optional subtle signature detail: a small semicircular notch at the top right of the
"o". Single flat color: ink #1C1914 on a plain warm paper background #F6F2EA. Vector logo
style, centered, lots of empty space around it, no tagline, no icon, no mockup, no gradient,
no shadow, no texture, no 3D.
```

Pide de 4 a 6 variaciones. Para cambiar de dirección sin perder la base, cambia una sola frase,
por ejemplo:

- *"slightly geometric, built from circles and straight stems"*
- *"hand-drawn feel, like a confident brush marker, but clean"*
- *"bolder and more condensed, very sturdy"*

### Paso 2: afinar el elegido (adjunta la imagen elegida)

```text
Refine this exact wordmark. Keep the same letter shapes, weight and proportions. Make all curves
smooth and consistent, align the baseline and x-height precisely, make the stroke weight
uniform, and make the spacing optically even. Keep the dot of the "i" as a separate perfect
circle. Single flat color #1C1914 on #F6F2EA, vector style, no texture, no shadow.
```

### Paso 3: ícono de app «P» (adjunta el logotipo afinado)

```text
App icon derived from this wordmark: only the lowercase letter "p", using exactly the same
letterform, weight and curves as the "p" in the wordmark — do not redraw it in a new style.
Paper-colored letter #F6F2EA centered on a solid ink square #1C1914, the letter about 60% of the
icon height, optically centered. Flat, no gradient, no shadow, no rounded corners baked in
(the phone applies the mask). It must remain recognizable at 48 px and at 16 px.
```

Pide también la versión clara: P de tinta `#1C1914` sobre papel `#F6F2EA`.

### Paso 4: temporadas (adjunta el logotipo y el ícono finales)

Una petición por temporada, con la misma estructura:

```text
Seasonal variant of this exact logo. Do not change any letter. Only replace the dot of the "i"
with [SÍMBOLO], same size and position as the original dot, in [COLOR]. Everything else stays
ink #1C1914 on paper #F6F2EA. Flat vector style, no gradient, no shadow.
Then the same for this app icon: keep the "p" identical and add only a small [SÍMBOLO] at the
top right of the bowl of the "p", in [COLOR], small enough to read as an accent, not a second
logo.
```

Rellena [SÍMBOLO] y [COLOR] así:

| Temporada             | [SÍMBOLO]                                                                                                              | [COLOR]   |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------- | --------- |
| Septiembre patrio     | *"five tiny five-pointed stars arranged in an X pattern, like the flag of Honduras"* (para el ícono: *"a tiny horizontal band of turquoise, white, turquoise"*) | `#22B8D6` |
| Navidad               | *"a simple five-pointed star with slightly rounded points"*                                                            | `#E2B341` |
| Semana Santa y verano | *"a small sun: a solid circle with eight short rounded rays"*                                                          | `#FF8A6B` |

Pide también **cada símbolo solo**, sobre fondo transparente o liso. Con eso puedo componerlo yo en
cualquier tamaño, aunque la IA no lo haya colocado perfecto.

## 7. Qué traerme de vuelta

1. El logotipo final y el ícono final, en SVG si la herramienta lo permite (Recraft sí). Si no,
   en PNG de 2048 px o más, sobre fondo liso.
2. Los tres símbolos de temporada sueltos, y las versiones compuestas si salieron bien.
3. Si dudas entre dos direcciones, tráeme las dos y las comparamos con capturas en la app real.

Con eso hago aquí:

- **El kit v3:** vectores limpios, iconos de Android (adaptativo y monocromo) y favicons de la web.
- **Los colores por tema:** el logo pintado con la tinta y el fondo de cada tema, en código.
- **Los íconos de temporada:** íconos alternativos de la app que cambian con la temporada. Android
  los soporta; en iOS, el usuario ve un aviso al cambiar de ícono.
- **Las animaciones del logo,** hechas en la app y no con la IA. Por ejemplo, el punto de la «i»
  cae como moneda y rebota, o se transforma en el símbolo de la temporada.
