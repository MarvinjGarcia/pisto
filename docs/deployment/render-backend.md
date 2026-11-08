# Backend de Pisto en Render

Esta configuración despliega únicamente NestJS. No modifica Supabase, no ejecuta
migraciones ni importa datos. No necesita `supabase login` ni cambiar la cuenta
de Tally. La web y la APK se conectarán después a la URL HTTPS resultante.

## 1. Preparar lo que se publicará

Revisar y subir a tu repositorio los cambios que quieras desplegar, incluyendo
`render.yaml`. No incluir `.env`, respaldos, contraseñas ni claves de firma.
Coordinar con quien esté modificando la interfaz antes de hacer commits.

La compilación usa el `package-lock.json` del monorepo y solo el workspace API.
No cambiar Root Directory a `apps/api`. Node se fija en 24.17.0, igual que `.nvmrc`.

## 2. Crear el servicio (recomendado: configuración manual inicial)

En tu cuenta personal de Render: **New > Web Service**, conecta el repositorio
y selecciona la rama que contiene los cambios aprobados.

| Campo | Valor |
| --- | --- |
| Name | `pisto-api` (Render puede asignar otro subdominio) |
| Runtime | Node |
| Root Directory | Vacío: raíz del repositorio |
| Build Command | `npm ci --workspace @money-manager/api --include=dev && npm run build --workspace @money-manager/api` |
| Start Command | `node apps/api/dist/main.js` |
| Instance Type | **Free** |
| Health Check Path | `/api/v1/health` |
| Auto-Deploy | **After CI Checks Pass** |

Si el servicio ya existe, cambiar también **Settings → Health Check Path** a
`/api/v1/health` en Render. Editar el YAML no actualiza un servicio creado
manualmente. Este chequeo comprueba que el proceso responde sin esperar una
conexión del pool ocupado por consultas o importaciones. `/health/ready` se
conserva para diagnosticar PostgreSQL; su espera puede exceder los cinco segundos
del chequeo de Render. Véase https://render.com/docs/health-checks.

Elegir una región cercana a tu proyecto Supabase cuando sea posible. No crear
una base de datos en Render. No seleccionar planes de pago ni activar ampliaciones.

## 3. Variables y certificado

Configurar estas variables en Render, no en archivos versionados:

| Variable | Valor |
| --- | --- |
| `NODE_VERSION` | `24.17.0` |
| `NODE_ENV` | `production` |
| `HOST` | `0.0.0.0` |
| `CORS_ORIGINS` | `http://localhost:5173` por ahora; después añadir el origen HTTPS exacto de la web separado por coma |
| `SUPABASE_URL` | URL de tu proyecto personal `loasrjnvhsalzwcinucl` |
| `SUPABASE_PUBLISHABLE_KEY` | Clave pública del mismo proyecto personal |
| `DATABASE_URL` | URI **Session pooler**, con contraseña codificada si tiene caracteres especiales |
| `DATABASE_CA_CERT_PATH` | `/etc/secrets/prod-ca-2021.crt` |
| `MCP_PUBLIC_URL` | URL HTTPS real del servicio seguida de `/api/v1/mcp` |
| `MCP_OWNER_USER_ID` | UUID de tu usuario de Supabase Auth; restringe el MCP a tu cuenta |

Render proporciona `PORT`: no fijarlo manualmente. La API actual no utiliza
`SUPABASE_SECRET_KEY`; no subir esa clave innecesariamente. Nunca enviar la URI
de PostgreSQL ni claves secretas al frontend o a la APK.

En Supabase personal: **Connect > Session pooler**, copiar la URI exacta.
Usa puerto **5432**, usuario `postgres.loasrjnvhsalzwcinucl` y el host del pooler
que muestra el panel. No adivinar región/host ni usar aquí la URI directa
`db.loasrjnvhsalzwcinucl.supabase.co`, que puede requerir IPv6.

En **Environment > Secret Files**, añadir:

- Filename: `prod-ca-2021.crt`.
- Contents: contenido completo del certificado descargado de Supabase, incluyendo
  BEGIN/END CERTIFICATE. Archivo local actual: `C:\PROJECTS\MM\prod-ca-2021.crt`.

La verificación TLS está activada. Si el pooler devuelve un error de confianza,
comprobar la cadena/certificado aplicable al endpoint en Supabase; no usar
`rejectUnauthorized: false` ni `NODE_TLS_REJECT_UNAUTHORIZED=0`. No añadir parámetros
`sslmode`/`sslrootcert` en la URI que reemplacen la configuración TLS del cliente.

La configuración local puede conservar su URI directa y ruta Windows al certificado.

## 4. Desplegar y comprobar

Crear el servicio con sus variables y certificado, o guardarlos y ejecutar
**Manual Deploy > Deploy latest commit**. La URL real aparece en el panel:
no asumir que `pisto-api.onrender.com` esté disponible.

Desde PowerShell, sustituir el ejemplo por esa URL:

```powershell
$pistoApiUrl = 'https://TU-SERVICIO.onrender.com'
Invoke-RestMethod "$pistoApiUrl/api/v1/health"
Invoke-RestMethod "$pistoApiUrl/api/v1/health/ready"
```

Readiness debe devolver `status: ok` y `database: connected`. Este check ejecuta
solo `SELECT 1`: no valida migraciones, autenticación ni el flujo financiero completo.
Después comprobar desde la web local el inicio de sesión y lectura de un espacio
existente usando temporalmente la URL remota en `VITE_API_BASE_URL` (incluye
`/api/v1`). No crear ni borrar movimientos reales para probar conectividad.
Swagger está deshabilitado en producción; `/docs` no debe mostrar documentación.

No ejecutar `db:reset`, seeds ni importaciones. Si faltara una migración, revisar
su estado y alcance por separado antes de aplicarla a la base existente.

## Blueprint opcional

`render.yaml` permite crear el mismo servicio con **New > Blueprint**.
Las variables `sync: false` se completan en el panel. El certificado no está en
Git y se añade como Secret File después de crear el servicio; el primer arranque
puede fallar hasta añadirlo y volver a desplegar. No crear un segundo servicio si
ya creaste el anterior manualmente. El plan y los despliegues automáticos quedan
declarados como `free` y `checksPass`.

## Despliegue automático (configurado)

Render espera a que pasen las comprobaciones del commit enviado a `main`.
Los filtros incluyen `apps/api/**`, `package.json`, `package-lock.json`, `.nvmrc`,
`render.yaml` y `.github/workflows/**`. Cambios exclusivamente visuales en web o
móvil no despliegan la API; cambios del lockfile compartido sí pueden hacerlo.
El CI actual comprueba web/API y Flutter. Si alguna comprobación falla, el
despliegue automático queda bloqueado; no saltarse la validación para publicarlo.
Un commit local no despliega: hay que subirlo a GitHub.
No se ejecutan migraciones ni se genera la APK automáticamente.

## Límites y fallos habituales

### Home con un espacio grande

Las lecturas del cliente móvil comparten un límite de dos peticiones simultáneas,
incluyendo sus reintentos. El home conserva sus seis recursos sin lanzar todos a
la vez ni bloquear escrituras detrás de ellos. La API mantiene las consultas
materializadas de cuentas y del resumen de movimientos.

Para medir las consultas actuales por separado: compilar la API y ejecutar
`node tools/diagnose-home.mjs`. Utiliza la conexión local configurada, transacciones
de solo lectura con el rol de usuario y un límite de cuatro segundos por SQL.
Imprime únicamente cantidades, tiempos y códigos de error; no saldos ni nombres.
El diagnóstico del 11 de octubre de 2026 sobre 1,324 movimientos dio 510–800 ms
por recurso desde el equipo de desarrollo. Esto no reproduce la concurrencia,
la red ni los recursos de Render y no demuestra que producción esté corregida.

`/api/v1/health` expone `revision` (`RENDER_GIT_COMMIT`, o null fuera de Render)
para verificar qué commit está desplegado y evitar confundir una APK nueva con
una API actualizada. El backend y la APK se publican por separado.

- Free se duerme tras 15 minutos sin tráfico y puede tardar aproximadamente un
  minuto en despertar. No agregar pings periódicos para impedir la suspensión.
- Sin tarjeta, exceder determinadas cuotas puede suspender el servicio o builds.
  Si añades tarjeta, revisar límites de gasto y posibles excedentes antes de hacerlo.
- El disco es efímero: no guardar recibos, respaldos ni datos permanentes allí.
- Build falla: comprobar Node, lockfile y que Root Directory esté vacío.
- `ENOENT` del certificado: revisar Secret File y ruta `/etc/secrets/...`.
- Readiness 503: revisar URI del Session pooler, contraseña, certificado y estado
  del proyecto Supabase. No pegar logs que contengan credenciales.
- CORS: añadir solo los orígenes reales; no usar `*` para resolver el fallo.
- Un rollback del código no revierte cambios de esquema de la base.

Referencias: [Blueprint](https://render.com/docs/blueprint-spec),
[Secret Files](https://render.com/docs/configure-environment-variables),
[límites gratuitos](https://render.com/docs/free),
[conexiones Supabase](https://supabase.com/docs/guides/database/connecting-to-postgres).
