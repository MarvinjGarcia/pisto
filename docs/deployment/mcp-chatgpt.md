# MCP de Pisto para ChatGPT

La primera versión ofrece solo cuatro herramientas de lectura: espacios, saldos,
movimientos y resumen de ingresos/gastos. Los importes se devuelven en unidades
menores y los totales se separan por moneda. No hay herramientas de escritura.

## Preparar el despliegue

1. Desplegar la API y la web con estos cambios. La ruta pública del servidor será
   `https://TU-API/api/v1/mcp`; la web debe servir `/oauth/consent` como SPA.
   Aplicar primero la migración `20261108000200_mcp_oauth_read_only.sql` en
   Supabase de producción, después de revisar la migración anterior pendiente.
2. En Render, configurar `MCP_PUBLIC_URL` con esa URL exacta y
   `MCP_OWNER_USER_ID` con el UUID del único usuario autorizado. Mantener las
   variables existentes de Supabase y PostgreSQL. No poner estos valores en la web.
3. En el proyecto **de producción** de Supabase, habilitar **Authentication →
   OAuth Server**, establecer el Authorization Path `/oauth/consent` y habilitar
   Dynamic Client Registration. Configurar Site URL con el origen HTTPS real de
   la web, que debe tener la misma cuenta de Pisto iniciada.
4. En Supabase, revisar las claves JWT. Para OAuth se recomiendan claves
   asimétricas. Las políticas RLS existentes siguen aislando los datos por usuario.
5. Desde ChatGPT web, añadir un servidor MCP personalizado con la URL de la API.
   Completar el consentimiento de Pisto e instalar el plugin generado. Probar
   `list_workspaces`, `get_balances` y `list_movements` con datos propios.

El servidor publica el descubrimiento OAuth en
`/.well-known/oauth-protected-resource/api/v1/mcp` (y en la ruta raíz
`/.well-known/oauth-protected-resource`). Las peticiones sin sesión a
`/api/v1/mcp` responden `401` con una cabecera `WWW-Authenticate` que apunta al
documento. La ruta anterior `/api/v1/mcp/oauth-protected-resource` sigue
disponible por compatibilidad.
`initialize` y `tools/list` son públicos para que ChatGPT descubra las cuatro
herramientas y su requisito OAuth; `tools/call` verifica el token antes de
consultar cualquier dato financiero.
Un token ordinario de la app no sirve: se exige `client_id` OAuth y la identidad
se verifica con Supabase en cada petición. La API rechaza escrituras con tokens
OAuth y la migración bloquea las actualizaciones directas de perfil y espacio.
Sin `MCP_OWNER_USER_ID` el acceso se deniega. La web muestra nombre del cliente,
destino y scopes antes de autorizar.

Supabase OAuth usa scopes para información de identidad, no para restringir las
tablas financieras. El límite de solo lectura está en las herramientas MCP; no
deben añadirse herramientas de escritura sin una revisión separada.

El servicio gratuito de Render puede tardar en responder tras estar inactivo.
Antes de cambiar a un plan de pago, verificar si ese retraso afecta el flujo de
conexión de ChatGPT.
