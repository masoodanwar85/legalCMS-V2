---
name: new-module
description: Create a new LegalCMS feature module (matters, clients, documents, billing, ...) with its ModuleConfig, migration, repository, service, API handler, permissions, Vue screens and specs. Use when asked to add a module or a new feature area.
---

# Create a LegalCMS feature module

Ask for, or decide and state, four names first:

| What | Example |
| --- | --- |
| Folder and WireBox namespace | `matters` |
| API resource path | `/api/v1/matters` |
| Permission prefix | `matters.view`, `matters.manage` |
| Vue route and menu label | `/matters`, "Matters" |

Then build it in this order, one step at a time:

1. `app/modules/<name>/ModuleConfig.cfc` with `this.cfmapping` and
   `this.modelNamespace` set to `<name>`, `this.dependencies = [ "core" ]`, and an
   `onLoad` that registers its API routes, permissions and navigation with Core's
   registries. Never edit Core or `app/config/Router.cfc` for a module.
2. A migration under `resources/database/migrations/` named
   `YYYY_MM_DD_HHMMSS_create_<name>_tables.cfc`, following
   `.claude/rules/migrations.md` (`firm_id`, composite foreign keys, CASCADE (never RESTRICT)
   between business tables, `version` on edited tables).
3. `models/<Entity>.cfc` (a plain value object) and
   `models/<Entity>Repository.cfc` (qb, every query scoped by
   `TenantContext.getCurrentTenantId()`).
4. `models/<Entity>Service.cfc` with validation and business rules. No HTTP.
5. `handlers/<Entity>Api.cfc` extending `core.models.api.ApiHandler`, declaring
   `variables.permissions`, calling the service, and recording changes on
   every write. `refuseMissing()` for required fields, `refuseIfStale()` on
   every update.
6. Specs in `tests/specs/integration/<name>/`: happy path, validation, permission
   refused, and cross-firm isolation (firm B gets a 404 for firm A's row).
7. Front end in `web/src/modules/<name>/`: `api.ts` (typed calls through
   `src/api/client.ts`), views using PrimeVue `DataTable` and form components,
   routes added to the router, and a menu entry in `AppLayout.vue`.
8. `docs/architecture/<name>.md`: what the module holds, its tables, its
   permissions, and anything deliberately postponed. Start from the plan's
   module specs in `docs/plan/modules/` (see `docs/plan/README.md` for which
   ones this module covers) and its chapter in `docs/plan/knowledge/`.
9. A page in `docs/user-guide/` (linked from its README) written for people who
   use the software, and the module's items and a changelog row in
   `docs/FEATURES.md`.

Before finishing: run the `tenant-isolation-reviewer` and `cfml-reviewer`
agents, `npm run build`, `npx vitest run` and `npm run lint` in `web/`, and the
module's TestBox bundle. Reinitialise with `/healthcheck?fwreinit=1` first.
