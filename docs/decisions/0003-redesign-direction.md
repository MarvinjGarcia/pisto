# ADR 0003: Dirección del rediseño y orden de trabajo

- Estado: aceptada
- Fecha: 2026-10-09

## Contexto

Las auditorías [web](../ux/web-audit.md) y [móvil](../ux/mobile-audit.md) concluyen que la
interfaz es funcional pero genérica (aspecto de plantilla en índigo, sin movimiento) y que el flujo
principal, registrar movimientos, es lento. El uso inicial es personal, con posible
publicación en Google Play. La regla de `docs/plan.md` exige acuerdo expreso para ampliar el
alcance posterior al MVP; este documento lo registra.

## Decisión

1. **Dirección visual**: utilitaria y densa con calidez. Interfaz compacta, numerales
   protagonistas y listas claras (patrones de Phantom y Airbnb), neutros cálidos, color
   semántico de ingreso y gasto separado de la marca, y momentos puntuales de deleite
   (patrón Duolingo) sin aplicarlos a toda la interfaz. La [vista previa](../ux/style-preview.html)
   fue revisada y aprobada el 2026-10-09 (estilo, densidad y tono).
   - **Color de acción**: amarillo caléndula (botón principal, pestaña activa, enlaces).
     Aprobado.
   - **Color de marca** (logo e icono): **Tinta** (monocromo cálido), elegido el 2026-10-09;
     distinto del amarillo. Se evaluaron también Petróleo, Terracota y Pizarra.
2. **Móvil primero**. Web y Flutter comparten una única fuente de tokens de diseño.
3. **Ampliación de alcance aprobada**: nuevo hito 10 (identidad y rediseño) y hito 11
   (publicación en Google Play). Se permite ampliar API y base de datos para ello.
4. **Capturas de auditoría fuera de Git**; se versiona el código que las regenera
   (`tools/ux-audit`). Nunca se capturan ni se suben datos reales.
5. **Fuera de este alcance**: funcionamiento sin conexión, bloqueo biométrico, iOS y
   widgets (hito 12 propuesto).
6. **Nombre, logo e identificador de aplicación** se deciden en la fase 10.1 y se registran
   en el ADR 0004, antes de generar iconos o ficha.

## Reglas

- La marca no usa índigo ni violeta. Ingreso y gasto usan colores semánticos distintos
  entre sí y de la marca; los gráficos incluyen etiqueta o patrón, no solo color.
- Contraste validado por script: texto ≥ 4,5:1, componentes y series de gráficos ≥ 3:1,
  en claro y oscuro.
- Todo movimiento respeta la preferencia del sistema de reducir animaciones.
- Cambios de API y base de datos siguen las reglas existentes: migración nueva con versión
  mayor, validada con rollback antes de aplicar, políticas RLS y pruebas, sin clave
  `service_role` en la API ni en los clientes, escrituras atómicas e idempotentes.
- Librerías candidatas (web: ECharts con `vue-echarts`, Reka UI, `motion-v`; móvil:
  `fl_chart`, `go_router`, `animations`, `intl`): se adoptan solo tras comprobar versión,
  licencia, mantenimiento y peso, y cada una se anota aquí al incorporarse.
- Cada fase termina con la puerta de salida de `docs/plan.md` más las comprobaciones de
  `docs/ux/redesign-plan.md`.

## Consecuencias

- Las secciones de tema y de gráficos de `docs/web-architecture.md`,
  `docs/mobile-architecture.md` y `docs/statistics-settings.md` (tema índigo, barras
  HTML/CSS) quedarán obsoletas y deben actualizarse en las fases correspondientes.
- Aumenta la superficie de pruebas (SQL/RLS, API, widgets, web) y el número de dependencias.
- El nombre pasa a ser una decisión previa a la identidad visual, no posterior.
