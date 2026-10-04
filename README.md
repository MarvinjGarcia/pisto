# Money Manager

Aplicación personal para administrar cuentas, ingresos, gastos, transferencias y presupuestos. El proyecto nace preparado para múltiples usuarios y para importar, de forma segura, respaldos de Money Manager (`.mmbackup`) sin copiar su modelo de datos interno.

## Aplicaciones

| Ruta | Tecnología | Propósito |
| --- | --- | --- |
| `apps/web` | Vue 3, Vite y TypeScript | Aplicación web responsive |
| `apps/mobile` | Flutter | Aplicación Android |
| `apps/api` | NestJS y Fastify | API REST y reglas de negocio |
| `supabase` | PostgreSQL | Migraciones, políticas RLS y pruebas de base de datos |
| `tools/money-manager-importer` | Node.js | Adaptador futuro para archivos `.mmbackup` |

## Requisitos

- Node.js 24.12 o superior.
- npm 11 o superior.
- Flutter 3.47 o superior.
- Docker Desktop para ejecutar Supabase localmente, cuando se incorpore la primera migración.

## Instalación

```bash
npm install
cd apps/mobile
flutter pub get
```

Copia los archivos de ejemplo antes de iniciar los servicios:

```powershell
Copy-Item apps/api/.env.example apps/api/.env
Copy-Item apps/web/.env.example apps/web/.env
```

No agregues los archivos `.env` al repositorio.

## Desarrollo

Desde la raíz:

```bash
npm run dev:api
npm run dev:web
```

Para Android:

```bash
cd apps/mobile
flutter run
```

Direcciones locales predeterminadas:

- Web: `http://localhost:5173`
- API: `http://localhost:3000/api/v1`
- Swagger: `http://localhost:3000/docs`
- Health check: `http://localhost:3000/api/v1/health`

## Verificación

```bash
npm run check
cd apps/mobile
flutter analyze
flutter test
```

## Principios del proyecto

- El saldo se deriva de movimientos contables; no es la fuente principal de verdad.
- Los importes se almacenan en unidades monetarias menores y nunca en punto flotante.
- Toda información financiera pertenece a un `workspace`.
- Las políticas de Row Level Security deben impedir el acceso entre usuarios.
- Los respaldos, bases SQLite, recibos y secretos nunca se versionan.
- El formato `.mmbackup` es una entrada del importador, no el diseño de nuestra base de datos.

Consulta [la arquitectura](docs/architecture/overview.md) y [las decisiones registradas](docs/decisions/0001-foundation.md) para más contexto.

## Estado

Fundación técnica inicial. Todavía no existen autenticación, modelo financiero ni importación de datos.
