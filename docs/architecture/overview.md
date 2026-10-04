# Arquitectura

## Contexto

Money Manager tendrá dos clientes independientes que comparten una API y el mismo modelo financiero:

```text
Vue web ------\
               >-- NestJS API -- PostgreSQL
Flutter Android/
                              \- Supabase Auth y Storage
```

## Límites

- `apps/web` contiene únicamente experiencia web y estado de interfaz.
- `apps/mobile` contiene únicamente experiencia Android y estado de interfaz.
- `apps/api` valida identidad, aplica reglas de negocio y coordina operaciones atómicas.
- `supabase` conserva migraciones, permisos RLS y pruebas de aislamiento.
- `tools/money-manager-importer` traduce formatos externos al modelo canónico.

## Contrato

NestJS publicará OpenAPI. Los clientes TypeScript y Dart se generarán desde ese contrato para evitar modelos divergentes.

## Multiusuario

Cada registro financiero pertenecerá a un `workspace`. La membresía definirá los permisos `owner`, `admin`, `member` y `viewer`. Un usuario nuevo recibirá un workspace personal, que podrá compartirse más adelante.

## Dinero

Los importes se guardarán como enteros en unidades menores junto con su código ISO 4217. Una transferencia será una operación atómica con una salida y una entrada. Los saldos se derivarán de las entradas contables.

## Importación

El respaldo de Money Manager nunca será una dependencia de desarrollo. El importador validará, previsualizará y transformará el archivo en una transacción, guardando referencias externas para impedir duplicados.

