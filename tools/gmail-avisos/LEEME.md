# Avisos del banco → Pisto «Por confirmar»

Este script corre en **tu** cuenta de Google. Cada 10 minutos busca solo los
correos de los bancos (BAC, Promerica, Ficohsa, Atlántida y Kash) y los manda a
Pisto. Pisto los convierte en movimientos «Por confirmar»: tú decides cuáles se
guardan.

- Pisto nunca tiene acceso a tu correo; solo recibe esos avisos.
- No guarda el correo: lee el monto, el comercio, la fecha y los últimos 4
  dígitos de la tarjeta, y descarta el resto.
- Lo apagas cuando quieras (ver «Apagarlo»).

## 1. Crea tu llave en Pisto

En la app: **Más → Avisos del banco → Crear llave**. Cópiala; se muestra una
sola vez. Empieza con `pisto_nk_`.

## 2. Pega el script en tu cuenta de Google

1. Entra a <https://script.google.com> con la cuenta donde te llegan los
   avisos y toca **Nuevo proyecto**.
2. Ponle de nombre «Avisos Pisto».
3. Borra lo que trae `Código.gs` y pega todo el contenido de
   `avisos-pisto.gs`. Guarda (Ctrl+S).
4. A la izquierda, **⚙ Configuración del proyecto → Propiedades de la
   secuencia de comandos → Agregar propiedad**:
   - Propiedad: `PISTO_KEY`
   - Valor: la llave que copiaste.
   Guarda.

## 3. Actívalo

1. Vuelve al editor (`< >` a la izquierda).
2. Arriba, en la lista de funciones, elige `instalar` y toca **Ejecutar**.
3. Google pide permiso: elige tu cuenta. Como el script es tuyo y no está
   publicado, Google avisa «Google no verificó esta app»: toca
   **Configuración avanzada → Ir a Avisos Pisto** y **Permitir**. Los permisos
   son para leer tu Gmail (el script solo busca a los bancos), conectarse a
   Pisto y programarse cada 10 minutos.
4. Listo. La primera vez manda los avisos de los últimos 7 días.

## Si usas otra cuenta (por ejemplo, la del trabajo para la planilla)

Repite los pasos 2 y 3 en esa cuenta. Puedes usar la misma llave o crear otra.

## Apagarlo

- En el editor, ejecuta `desinstalar`; o
- en Pisto, **Más → Avisos del banco**, revoca la llave. El script deja de
  funcionar al instante.

## Si algo no llega

En el editor, **Ejecuciones** (a la izquierda) muestra cada vuelta. «Pisto
respondió 503» o un tiempo de espera es normal si Pisto estaba dormido: lo
reintenta en la siguiente vuelta.
