# Arquitectura web y tema

La web utiliza rutas hijas de `/dashboard` protegidas por el guard de autenticación.
`layouts/WorkspaceLayout.vue` carga la identidad, mantiene el espacio seleccionado y
presenta el menú común. El cambio de espacio desmonta el módulo para cancelar peticiones
anteriores y evitar conservar formularios o datos del otro espacio.

## Módulos

- `/dashboard`: resumen de saldos incluidos, separados por moneda.
- `/dashboard/accounts`: cuentas y saldos iniciales.
- `/dashboard/categories`: categorías de ingreso y gasto.
- `/dashboard/transactions`: registro, historial, filtros, correcciones y anulaciones.
- `/dashboard/imports`: análisis y confirmación de respaldo en un espacio nuevo.
- `/dashboard/statistics`: gráficos mensuales, categorías y totales con filtros.
- `/dashboard/settings`: perfil, zona horaria, espacio y preferencia de tema.

Cada módulo dispone de una entrada en `src/modules/finance`, con carga diferida por el
router. Los paneles y formularios existentes se reutilizan sin duplicar reglas. El resumen
permanece en `src/views/DashboardView.vue`. No usar una pantalla que reúna todos los CRUD.
Los módulos obtienen el espacio mediante `useWorkspace()`; el backend sigue siendo la
autoridad para permisos y aislamiento. No mantener cachés financieros entre rutas:
al entrar de nuevo se consultan los datos actualizados.

Para añadir un módulo: crear su carpeta y vista, registrar una ruta hija y añadir una
entrada al menú de WorkspaceLayout. Los componentes específicos pueden vivir junto a
su vista; los elementos compartidos permanecen en `src/components` y `src/lib`.

## Tema de Pisto

Los tokens de color, tipografía, radios y movimiento salen de `design/tokens.json`; `npm run tokens`
genera `src/assets/tokens.generated.css`, que `theme.css` importa (`npm run tokens:check` lo
vigila y valida los contrastes). La tipografía es Figtree (`@fontsource-variable/figtree`, OFL),
empaquetada con la web. El logotipo es `PistoLogo.vue` (`currentColor`, trazos generados por
`npm run brand`). Los nombres semánticos de abajo no cambian. Usar
`var(--color-surface)`, `var(--color-text)`, `var(--color-muted)`, `var(--color-border)`,
`var(--color-primary)`, `var(--color-accent)` y `var(--color-danger)` en componentes
nuevos. No introducir colores claros/oscuros fijos para controles o superficies.
Los colores personalizados de categorías son datos del usuario, no colores del tema.

`src/stores/theme.ts` controla Claro/Oscuro/Sistema. La elección se guarda en
`localStorage` bajo `money-manager.theme`, sin relación con datos financieros o sesión.
Sistema responde a cambios del dispositivo. `index.html` aplica la preferencia antes
del primer pintado para reducir el destello del tema claro. `color-scheme` también
adapta controles nativos. `ThemeControl` está disponible incluso en login.

El menú pasa a dos columnas en pantallas pequeñas y todos los controles conservan
indicadores de foco para navegación con teclado. Las rutas vuelven a cargar su contenido
al navegar; no necesitan eventos globales de actualización entre módulos.
# Estadísticas y configuración

Rutas independientes `/dashboard/statistics` y `/dashboard/settings`, con carga
diferida y el mismo contexto de espacio. Estadísticas agrega en backend y no
mezcla monedas. Configuración persiste perfil/espacio mediante endpoints protegidos
y reutiliza ThemeControl. Contratos y límites: `docs/statistics-settings.md`.
