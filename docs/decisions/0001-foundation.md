# ADR 0001: Fundación técnica

- Estado: aceptada
- Fecha: 2026-10-04

## Decisión

Se utilizará un monorepo privado con Vue 3 para web, Flutter para Android, NestJS con Fastify para la API y PostgreSQL/Supabase para persistencia, autenticación y archivos.

## Consecuencias

- Web y móvil compartirán el contrato OpenAPI, pero no componentes de interfaz.
- El backend concentrará las reglas financieras y las operaciones atómicas.
- PostgreSQL permitirá integridad relacional, reportes y aislamiento multiusuario.
- Las versiones gratuitas pueden tener pausas o arranques en frío; esto se acepta durante la fase personal.

