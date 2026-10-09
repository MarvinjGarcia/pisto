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
- Un proyecto alojado en Supabase para autenticación y persistencia.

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

Backend (en una terminal):

```powershell
cd C:\PROJECTS\MM\money-manager\apps\api
npm run dev
```

Frontend (en otra terminal):

```powershell
cd C:\PROJECTS\MM\money-manager\apps\web
npm run dev
```

Para Android:

```powershell
cd C:\PROJECTS\MM\money-manager\apps\mobile
flutter run
```

Direcciones locales predeterminadas:

- Web: `http://localhost:5173`
- API: `http://localhost:3000/api/v1`
- Swagger: `http://localhost:3000/docs`
- Health check: `http://localhost:3000/api/v1/health`
- PostgreSQL readiness: `http://localhost:3000/api/v1/health/ready` (503 si no está disponible)

La conexión PostgreSQL verifica el certificado TLS del servidor. Descarga el certificado CA desde
Supabase → Database Settings → SSL Configuration y configura su ruta absoluta en
`DATABASE_CA_CERT_PATH` dentro de `apps/api/.env`.

```env
DATABASE_CA_CERT_PATH=C:/ruta/al/prod-ca.crt
```

Desde la raíz, `npm run db:check` comprueba la conexión sin mostrar credenciales.
No utiliza la sesión de la CLI de Supabase. La primera migración ya se aplicó al proyecto personal
mediante una conexión directa, sin cambiar la sesión de Tally. Las futuras migraciones se guardan
en `supabase/migrations`; nunca uses `db:reset` contra el proyecto alojado.
La carpeta de migraciones permanece versionada; los respaldos permanecen fuera del repositorio.

Para revisar y aplicar futuras migraciones con conexión directa, desde la raíz:

```powershell
npm run db:migrate
npm run db:migrate -- --apply
```

El primer comando ejecuta las migraciones pendientes dentro de una transacción y la revierte.
El segundo las confirma. El ejecutor verifica el proyecto personal, utiliza TLS e historial
`supabase_migrations.schema_migrations`, y no cambia la cuenta de la CLI. Requiere la primera
migración ya instalada. No edites una migración aplicada: agrega un nuevo archivo con versión mayor.

## Verificación

```bash
npm run check
cd apps/mobile
flutter analyze
flutter test
```

## Principios del proyecto

La web utiliza Lucide (`@lucide/vue`) para iconos. Importa solo los iconos necesarios
en cada componente (por ejemplo, `import { Eye } from '@lucide/vue'`). Los botones
que contienen únicamente un icono deben tener `aria-label`; los iconos decorativos,
`aria-hidden="true"`. `apps/web/src/components/PasswordInput.vue` reutiliza esta convención
para mostrar y ocultar contraseñas.

- El saldo se deriva de movimientos contables; no es la fuente principal de verdad.
- Los importes se almacenan en unidades monetarias menores y nunca en punto flotante.
- Toda información financiera pertenece a un `workspace`.
- Las políticas de Row Level Security deben impedir el acceso entre usuarios.
- Los respaldos, bases SQLite, recibos y secretos nunca se versionan.
- El formato `.mmbackup` es una entrada del importador, no el diseño de nuestra base de datos.

Consulta [el plan por hitos](docs/plan.md), [la arquitectura](docs/architecture/overview.md)
y [las decisiones registradas](docs/decisions/0001-foundation.md) para más contexto.

## Estado

Conexión PostgreSQL implementada y primera migración financiera aplicada. El esquema incluye
perfiles, workspaces, miembros, cuentas, categorías, movimientos y entradas contables.
RLS permite lectura solo a miembros; las escrituras directas sobre tablas financieras permanecen
cerradas. Las cuentas se crean y editan mediante funciones acotadas que validan identidad y rol.
La migración crea un workspace personal para nuevos
usuarios de Supabase Auth. La web incluye registro, login, cierre de sesión y dashboard privado.
El backend verifica el token con Supabase Auth y `/api/v1/me` consulta el perfil y los espacios
con RLS y privilegios de usuario, no administrativos. Flutter e importación quedan pendientes.

### Cuentas financieras

En **Mi espacio**, crea cuentas de efectivo, banco, tarjeta de crédito u otro tipo.
Se soportan HNL, USD y EUR (dos decimales). Los saldos negativos representan deuda o sobregiro.
El saldo inicial crea un movimiento `opening_balance` junto con la cuenta, atómicamente;
un saldo cero no crea una entrada vacía. Cada intento usa un UUID estable para reintentos sin duplicados.
Los totales se calculan por moneda, respetando la opción de inclusión; no se mezclan monedas.
La edición cambia nombre, tipo e inclusión, nunca moneda ni saldo. No hay borrado de cuentas en este hito.
Los roles owner/admin/member pueden modificar; viewer solo consulta.

Endpoints autenticados:

- `GET /api/v1/workspaces/:workspaceId/accounts`
- `POST /api/v1/workspaces/:workspaceId/accounts`
- `PATCH /api/v1/workspaces/:workspaceId/accounts/:accountId`

La API recibe `openingBalanceMinor` como cadena de unidades menores, no como decimal flotante
(`"12345"` = 123.45), y devuelve `balance_minor` como cadena. Consulta los DTO en Swagger.
Las migraciones de este hito están en `supabase/migrations/20261009000200_account_operations.sql`.

### Categorías

En **Mi espacio → Categorías**, crea categorías de ingreso o gasto y elige color e icono.
La lista permite filtrar Todas/Gastos/Ingresos. Puedes editar nombre, color e icono, pero
no el tipo: se mantiene estable para proteger su relación con el historial. No se crean
categorías predeterminadas, ni se agrega borrado o archivado en este hito.

Los colores se validan como `#RRGGBB`, y los iconos son identificadores de un catálogo
controlado de Lucide (no URLs ni SVG proporcionados por el cliente). Las categorías
antiguas con iconos desconocidos usan una representación segura por defecto.
Owner/admin/member pueden modificar; viewer solo lee. Las escrituras directas en tablas
siguen prohibidas y cada creación usa un UUID estable para reintentos sin duplicados.

Endpoints autenticados:

- `GET /api/v1/workspaces/:workspaceId/categories`
- `POST /api/v1/workspaces/:workspaceId/categories`
- `PATCH /api/v1/workspaces/:workspaceId/categories/:categoryId`

Migración aplicada al proyecto personal: `supabase/migrations/20261009000300_category_operations.sql`.

### Configurar autenticación web

En `apps/web/.env`, configura `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`
y `VITE_API_BASE_URL` según `.env.example`. Solo utiliza la clave pública; nunca una clave
`service_role` ni credenciales PostgreSQL en el frontend. Reinicia Vite después de cambiar variables.
En Supabase → Authentication → URL Configuration, configura Site URL como
`http://localhost:5173` y permite `http://localhost:5173/login` en Redirect URLs para desarrollo.
Regístrate desde `/login`, confirma el correo si está habilitado y accede a `/dashboard`.
No es necesario iniciar sesión en la CLI ni modificar la cuenta de trabajo.

Las pruebas de SQL y RLS usan PostgreSQL embebido en memoria con identidades sintéticas;
no requieren Docker ni escriben en Supabase alojado.
