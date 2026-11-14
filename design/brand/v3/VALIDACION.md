# Validación del paquete v3

Realizada el 14 de noviembre de 2026.

| Comprobación | Resultado |
| --- | --- |
| Trazado D1 compartido por icono y nombre | Correcto; la p base y el nombre se reutilizan en todas las temporadas |
| SVG sin fuentes ni bitmaps incrustados | Correcto |
| Compatibilidad M/Q/L/Z del maestro base | Correcto |
| Transparencia de los nombres y p sueltos | Correcto |
| PNG de iconos cuadrados, opacos | Correcto |
| Zona segura Android | Menos de 31.01 dp de radio frente al límite de 33 dp; incluye los accesorios |
| Generador tools/brand/build.mjs del proyecto actual | Escribe la marca y pasa --check en una copia aislada con KIT=v3 |
| Flutter: todas las temporadas, nombre e icono | Prueba pasada; marco estable y sin errores de dibujo |
| Flutter: entrada y movimiento reducido | Prueba pasada |
| Vue: compilación y renderizado SSR | Ocho casos correctos: cuatro marcas por dos formatos |
| Android: aapt2 compile y link | Base, patrio, navidad y verano correctos, usando build-tools 36.1.0 / android-36 |
| Revisión visual | Las cuatro marcas, temporadas en claro y vista de tamaños; se corrigió el ruido de la banda blanca de la bandera |

Los resultados detallados están en qa.json y android-validation.json; manifest.json registra los hashes de los recursos.

## Límites

No se instaló ni se ejecutó una APK en un teléfono. La compilación y el enlazado comprueban los recursos, pero la integración debe revisar máscaras, tamaños, color y cambios de icono en un launcher real.

El proyecto del usuario no se modificó. Las pruebas del generador escribieron en pisto-brand-kit/.v3-consumer-check y la prueba Flutter utilizó las dependencias existentes del proyecto. Las modificaciones de la app que ya estaban presentes se conservaron.

Los accesorios finales son contornos planos limpiados a partir de los previews aprobados, por lo que eliminan las pequeñas variaciones de luz y textura de ImageGen. La composición estacional ya no depende de volver a generar la p.
