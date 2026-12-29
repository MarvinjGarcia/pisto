# Estadísticas y configuración

## Estadísticas

- Ruta web `/dashboard/statistics`; API `GET /api/v1/workspaces/:id/statistics`; en la app móvil,
  las pestañas Inicio y Estadísticas.
- Parámetros `from` y `to` en formato YYYY-MM-DD, ambos incluidos, con intervalo
  máximo de 3,660 días. Opcionales: `accountId` y `currency` (tres letras mayúsculas).
- **`granularity`** (`day`, `week` o `month`; por defecto `month`) elige el tramo de `series`.
  Las semanas son ISO (empiezan en lunes); el primer y el último tramo pueden ser parciales
  (solo cuentan los días dentro del rango) y se rotulan con su primer día. Cada respuesta lleva
  como máximo **400 tramos por moneda**: más allá devuelve 400 («Too many points…»). En la
  práctica, diario hasta 400 días, semanal hasta unos 7,6 años y mensual en todo el rango.
- **`compare=previous`** añade `previous`: el rango de **igual duración que termina el día
  anterior a `from`**, con los mismos filtros (`from`, `to`, `totals` y `categories`). Si en ese
  periodo una moneda no tuvo actividad, no aparece en `previous.totals` (el cliente la trata como
  cero). No hay comparación «mismo tramo del mes pasado»: quien la quiera pide dos rangos.
- Totales exactos en unidades menores, neto, cantidad de movimientos, distribución por
  categorías de ingreso y gasto y la serie por tramos, separados por moneda.
- `series` trae un elemento por tramo y moneda con actividad en el rango
  (`period` = primer día del tramo, `income`, `expense`, `net`); los tramos sin actividad
  aparecen con cero. `monthly` conserva la forma anterior (siempre mensual, con `month`
  `YYYY-MM`) para la web, que no ha migrado a `series`.
- Incluye historial de cuentas/categorías archivadas. Excluye transferencias,
  saldos iniciales y movimientos anulados; no es un informe de saldo patrimonial.
- Las fechas y los tramos usan la zona horaria del perfil.
- Lecturas con RLS y snapshot coherente. Viewer puede consultar su espacio;
  no se cargan todos los movimientos ni se convierten divisas en el cliente.

### Serie de saldo

`GET /api/v1/workspaces/:id/balance-series?from=&to=&granularity=&accountId=&currency=`
(`granularity` por defecto `day`; mismos límites de rango y de 400 tramos).

- A diferencia de estadísticas, **incluye todas las entradas** de movimientos no anulados
  (ingresos, gastos, transferencias y saldos iniciales) de las cuentas que cuentan para el
  total (`include_in_total`), archivadas incluidas, igual que `account_balances`. Con
  `accountId` se usa solo esa cuenta, aunque no cuente para el total.
- Por moneda devuelve `start` (saldo al cierre del día anterior a `from`) y `points`
  (`period`, `end` y `balance` al cierre de cada tramo; el último se corta en `to`). Una moneda
  solo aparece si tiene entradas hasta `to`.
- Es un acumulado exacto con enteros (`BigInt`): el último punto coincide con la suma de
  `account_balances` de esas cuentas (lo comprueba una prueba).

### Reparto de una categoría por nota

`GET /api/v1/workspaces/:id/statistics/category-notes?from=&to=&kind=&categoryId=&currency=`
(opcionales `accountId` y `limit`, 1–20, por defecto 8). Es el desglose de **una** categoría de
las de `categories`, con los mismos filtros, la misma zona horaria y las mismas reglas que el
informe (excluye anulados; cuenta archivada incluida). `kind` es `income` o `expense`; la moneda
es obligatoria (no se mezclan monedas). Solo lectura, sin migración.

- Las notas se agrupan sin mayúsculas, tildes ni espacios de más y se muestran con la grafía más
  reciente («netflix», «NETFLIX » y «Netflix» son una). Solo son un detalle las notas **de hasta
  24 caracteres** (`MAX_SUGGESTED_NOTE_LENGTH`, la misma regla que las sugerencias al registrar un
  movimiento): las vacías y las frases largas se juntan en `unnamed`.
- Respuesta: `items` (las `limit` notas de mayor importe: `note`, `amount`, `count`; a igualdad,
  más veces y luego por nota), `rest` (lo que no cupo en `items`), `unnamed` y `total`, los tres
  con `amount` (unidades menores, texto) y `count`. `items` + `rest` + `unnamed` = `total`, y
  `total` coincide con el importe y el número de movimientos de esa categoría en el informe
  (lo comprueba una prueba).
- Una categoría sin movimientos en el rango, de otro tipo o ajena devuelve todo a cero y `items`
  vacío; un espacio ajeno, 404; un rango imposible, 400.

### Rendimiento (referencia)

Con 1,324 movimientos y 47 categorías repartidos en un año, medido en PGlite (PostgreSQL en
proceso, sin red) con las mismas consultas: estadísticas diaria con comparación **138 ms** y
serie de saldo diaria **40 ms**. No es una medición contra Supabase: el coste de red se suma y
conviene repetirla con la base real. Las consultas filtran por `workspace_id` y `occurred_at`
(índice `financial_transactions_date_idx`). Un test de volumen en
`statistics.integration.spec.ts` falla si ambas juntas pasan de 3 s.

### Gráficas en la app móvil

- Biblioteca `fl_chart`; los importes siguen en `BigInt` y solo las coordenadas de dibujo pasan
  a `double`. Cada gráfica tiene resumen textual para lectores de pantalla y su equivalente en
  texto (lista de categorías, tabla de tramos); tocar una barra o una porción muestra el
  detalle bajo la gráfica, nunca solo en un globo.
- Colores de las donas validados con la guía de visualización (separación para daltónicos
  ≥ 16 en claro y oscuro): naranja, azul, aguamarina, violeta y magenta, más gris para «Otras».
  Ingreso en verde y gasto en tinta; el amarillo (acción) y el rojo (saldos negativos) no se usan
  para series.
- Inicio: saldo total con tendencia de 30 días, mes en curso con variación, gasto diario,
  reparto por categoría, cuentas y últimos movimientos; el ojo oculta todos los importes de la
  pantalla (preferencia local). Estadísticas: barras por semana, mes o año que cambian el
  periodo, resumen comparado con los mismos días del anterior y desglose por categoría o por
  cuenta. No usa `compare=previous`: pide el rango exacto (ver `docs/mobile-architecture.md`).

## Configuración

- Ruta web `/dashboard/settings`: perfil, seguridad y apariencia. El nombre y la moneda del espacio se cambian
  en `/dashboard/spaces`, como en la app.
- `PATCH /api/v1/me/settings`: `displayName` y `timezone` IANA válida para Node
  y PostgreSQL. Cada usuario modifica únicamente su propio perfil.
- `PATCH /api/v1/workspaces/:id/settings`: `name` y `baseCurrency`.
  Solo owner/admin, comprobados en API y política PostgreSQL. La migración
  `20261009000700_workspace_settings.sql` habilita exclusivamente esas columnas.
- La moneda base es un valor de referencia; no convierte ni reescribe cuentas,
  transacciones, saldos o importaciones existentes.
- Tema Claro/Oscuro/Sistema reutiliza la preferencia local del navegador,
  no crea otra configuración paralela. Los tokens índigo sirven a ambos módulos.
- En la app no hay una pantalla «Configuración»: el nombre, la zona y la contraseña están en Más → Mi perfil;
  el espacio, en Espacios; el tema, en Apariencia (ver `docs/mobile-architecture.md`, «Más y Mi perfil»).
- No incluye cambio de correo, gestión de miembros ni eliminación
  de datos. Esas funciones requieren un flujo separado. La
  contraseña se cambia con la sesión abierta, en web y app, después de comprobar la actual.
