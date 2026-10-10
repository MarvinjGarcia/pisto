# ux-audit

Capturas reproducibles de la web y de la app móvil con **datos de ejemplo** (4 cuentas,
8 categorías, 99 movimientos en 6 meses), para auditar la interfaz y comparar **antes/después**
de cada fase del rediseño (ver `docs/ux/`).

Seguridad: ninguna captura usa tu Supabase, tu API ni tus credenciales.

- **Web**: la API y Supabase se simulan en el navegador (`web/mock.mjs`); toda petición a un
  origen distinto del servidor de desarrollo se aborta y se registra.
- **Móvil**: se compila la app real para navegador con repositorios en memoria
  (`apps/mobile/tool/ux_audit/audit_main.dart`). La compilación se hace sobre una **copia
  temporal**: la app no se modifica y no se copia `dart-defines.local.json`. El archivo vive dentro
  del paquete Flutter (carpeta `tool/`, que no se incluye en la app) para que el editor lo
  resuelva sin errores y `flutter analyze` lo vigile.

Las imágenes se guardan en `output/ux-audit/<web|mobile>/<etiqueta>/`, carpeta **ignorada por
git**: cada ronda pesa unos 3 MB y los PNG no se pueden reducir del historial. Lo versionado es
este código; las capturas se regeneran.

## Requisitos

- Node 24 y `npm install` en la raíz (usa `playwright-core`).
- Microsoft Edge instalado (o `UX_BROWSER_CHANNEL=chrome` para usar Chrome).
- Web: servidor en marcha (`npm run dev:web`, `http://localhost:5173`) y `apps/web/.env`
  presente (el cliente de Supabase lo necesita para arrancar). `UX_WEB_URL` cambia la URL.
- Móvil: Flutter en el `PATH`.

## Uso

```bash
# Web (etiqueta "before", "after-fase-2", etc.)
node tools/ux-audit/web/capture.mjs before

# Móvil: compilar una vez (o tras cambiar lib/) y capturar
node tools/ux-audit/mobile/build.mjs
node tools/ux-audit/mobile/capture.mjs before
```

Al terminar, cada comando imprime un resumen con el número de capturas, las peticiones
externas bloqueadas (debe estar vacío) y los errores. En web, `report.json` incluye métricas
(desbordes, objetivos táctiles pequeños, animaciones activas, posición del primer `<h1>`).
En móvil se generan además cuatro hojas de contacto (`sheet1.png` … `sheet4.png`).

## Mantenimiento

- Si cambian los textos o la navegación, ajusta los selectores de `web/capture.mjs` y
  `mobile/capture.mjs` (la app móvil se maneja por etiquetas de accesibilidad).
- Si cambian las interfaces de los repositorios de Flutter (`FinanceRepository`,
  `MovementRepository`, `StatisticsRepository`, `SettingsRepository`, `AuthGateway`), actualiza
  `apps/mobile/tool/ux_audit/audit_main.dart`.
- Si la API añade endpoints usados por pantallas nuevas, simúlalos en `web/mock.mjs`
  (`unmocked` en el resumen avisa de rutas sin simular).
