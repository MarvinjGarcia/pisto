# Pisto

[![CI](https://github.com/MarvinjGarcia/pisto/actions/workflows/ci.yml/badge.svg)](https://github.com/MarvinjGarcia/pisto/actions/workflows/ci.yml)

**A personal finance app: know where your money goes.** Log an expense in a few taps, see your balance for each account and understand your month at a glance. It works with lempiras, dollars or euros, on the web and on Android.

**[Try it live at pisto.pages.dev →](https://pisto.pages.dev/)**

<p align="center">
  <img src="docs/images/landing.webp" alt="Pisto's landing page with sample data" width="100%">
</p>
<p align="center">
  <img src="docs/images/inicio.png" alt="Home screen: total balance and this month's income and expenses" width="31%">
  <img src="docs/images/cuentas.png" alt="Accounts: a wallet with cash, a credit card and a bank account" width="31%">
  <img src="docs/images/estadisticas.png" alt="Statistics: spending per day and per category" width="31%">
</p>
<p align="center"><sub>All screenshots use sample data.</sub></p>

I built it from scratch as a personal project: database, API, web app, Android app and brand.

## Stack

| Part | Technology |
| --- | --- |
| Web | Vue 3, Vite and TypeScript |
| Android | Flutter |
| API | NestJS on Fastify |
| Database | PostgreSQL on Supabase, with Row Level Security |
| CI | GitHub Actions: checks for the web app, the API and the Flutter client |

## How it works

- **Balances come from ledger entries**, not from a stored number, so they always add up.
- **Money is stored in minor units** (cents), never as floating point.
- **Every record belongs to a workspace.** Row Level Security blocks access between users. Direct writes to financial tables are closed; changes go through scoped database functions that check identity and role.
- **Safe retries:** each create carries a stable UUID, so repeating a request never duplicates a transaction.
- **Archive instead of delete:** accounts and categories can be archived and restored without touching history or balances.
- **Import from Money Manager backups** (`.mmbackup`) without copying that app's internal data model.
- **On Android:** a quick-add tile and a home-screen widget, biometric unlock, and light and dark themes.

## Repository

| Path | What it is |
| --- | --- |
| `apps/web` | Responsive web app |
| `apps/mobile` | Android app |
| `apps/api` | REST API and business rules |
| `supabase` | Migrations, RLS policies and database tests |
| `tools/money-manager-importer` | Future standalone adapter for `.mmbackup` files (the import itself lives in the API) |
| `docs` | Development guide, architecture and decision records |

## Documentation

The detailed documentation is in Spanish:

- [Development guide](docs/desarrollo.md): requirements, setup, migrations and checks.
- [Architecture](docs/architecture/overview.md) and [decision records](docs/decisions/0001-foundation.md).
- [Milestone plan](docs/plan.md).
