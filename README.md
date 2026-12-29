# Pisto

[![CI](https://github.com/MarvinjGarcia/pisto/actions/workflows/ci.yml/badge.svg)](https://github.com/MarvinjGarcia/pisto/actions/workflows/ci.yml)

Pisto is a personal finance app for knowing where your money goes. Log an expense in a few taps, see the balance of each account and compare this month with the last one. It works with lempiras, dollars or euros, on the web, Android and iOS.

**[Try it live at pisto.pages.dev →](https://pisto.pages.dev/)**

<p align="center">
  <img src="docs/images/landing.webp" alt="Pisto's landing page with sample data" width="100%">
</p>
<p align="center">
  <img src="docs/images/inicio.png" alt="Home screen with the total balance, the wallet of accounts and the latest movements" width="31%">
  <img src="docs/images/cuentas.png" alt="The wallet open, with every account and its balance" width="31%">
  <img src="docs/images/estadisticas.png" alt="Statistics for the month against the previous one, with spending by category" width="31%">
</p>
<p align="center"><sub>All screenshots use sample data.</sub></p>

I built it from scratch as a personal project, from the database and the API to the web app, the mobile app and the brand.

## Stack

| Part | Technology |
| --- | --- |
| Web | Vue 3, Vite and TypeScript |
| Android and iOS | Flutter |
| API | NestJS on Fastify |
| Database | PostgreSQL on Supabase, with Row Level Security |
| CI | GitHub Actions: checks for the web app, the API and the Flutter client |

## How it works

- Balances come from ledger entries, not from a stored number, so they always add up.
- Money is stored in minor units (cents), never as floating point.
- Every record belongs to a workspace. Row Level Security blocks access between users. Direct writes to financial tables are closed; changes go through scoped database functions that check identity and role.
- Each create carries a stable UUID, so repeating a request never duplicates a transaction.
- Accounts and categories are archived, not deleted, and can be restored without touching history or balances.
- Backups from Money Manager (`.mmbackup`) can be imported without copying that app's internal data model.
- The mobile app has biometric unlock, protected workspaces and light and dark themes. On Android it adds a quick-add tile and a home-screen widget.

## Repository

| Path | What it is |
| --- | --- |
| `apps/web` | Responsive web app |
| `apps/mobile` | Android and iOS app |
| `apps/api` | REST API and business rules |
| `supabase` | Migrations, RLS policies and database tests |
| `tools/money-manager-importer` | Future standalone adapter for `.mmbackup` files (the import itself lives in the API) |
| `docs` | Development guide, architecture and decision records |

## Documentation

The detailed documentation is in Spanish:

- [Development guide](docs/desarrollo.md): requirements, setup, migrations and checks.
- [Architecture](docs/architecture/overview.md) and [decision records](docs/decisions/0001-foundation.md).
- [Milestone plan](docs/plan.md).
