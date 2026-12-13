# Architecture overview

The decisions LegalCMS is built on, and the alternatives that were rejected.
Each later subsystem gets its own file in this folder.

---

## 1. Two applications, one repository

| Folder | What | Stack |
| --- | --- | --- |
| `/` | The API | ColdBox 8 on Adobe ColdFusion 2025, CommandBox, qb, MySQL 8 |
| `/web` | The front end | Vue 3, Vite, TypeScript, PrimeVue (Aura theme), Pinia, Vue Router |

The Vue app is a client of the REST API like any other. Screens and third-party
integrations use the same endpoints, so they cannot drift apart.

**Rejected: server-rendered ColdBox views (the myCFCMS admin approach).** It
reuses more code, but a practice system has many interactive screens (matter
dashboards, a drag-and-drop calendar, running timers, invoice line items, large
filterable grids) that are faster to build with PrimeVue's components. The
myCFCMS back end conventions are kept; only the screens differ.

In development Vite proxies `/api` to the ColdBox server, so the browser sees
one origin. In production the built `web/dist` is served from the same host as
the API, which keeps CORS out of the picture entirely.

## 2. Multi-tenancy: shared schema, `firm_id`

One database. A **firm** is a row in `firms`, and every firm-owned table carries
`firm_id`. This is the same model as myCFCMS (`sites` / `site_id`).

- **Why:** one migration run, cross-firm reporting for the platform owner stays
  an ordinary query, and one connection pool.
- **Cost:** isolation is enforced in queries, not by the database boundary. So
  the firm is resolved in exactly one place (`TenantContext`), repositories read
  it from there, and every endpoint has a spec proving one firm cannot see
  another's rows.
- **Rejected: schema or database per firm.** Stronger isolation, but every
  migration becomes a fan-out that can half-succeed, and connection handling
  grows with the number of firms. Kept as an option for a single large firm
  that contractually requires it.

**Resolving the firm:** from the subdomain (`<firm-slug>.<APP_BASE_DOMAIN>`),
then cross-checked against the signed-in user's firm. A token or session issued
for one firm is refused on another firm's host.

## 3. Users, roles, permissions

Copied from myCFCMS:

- A user belongs to exactly one firm (`users.firm_id`).
- Roles are defined per firm; permissions are a global catalogue declared by
  the code that implements them (`matters.view`, `billing.invoice.approve`).
- One platform super admin, who belongs to no firm.

## 4. Authentication

Opaque bearer tokens, as in myCFCMS, **not JWT and not cbSecurity**.

- 32 random bytes, hex, prefixed (`lcms_`), stored only as a SHA-256 hash.
- Bound to one firm and one user. Revoking the user revokes every token.
- **Why not JWT:** a JWT cannot be revoked before it expires without a deny
  list, which is a token table again. When a fee earner leaves a firm, their
  access must end at once.
- The Vue app signs in with email and password at `POST /api/v1/auth/login`
  and receives a 12-hour token. Refresh tokens and where the app stores them
  are decided in Group 4.

## 5. Modules

Each module lives in `app/modules/<name>` with its own `ModuleConfig.cfc`,
handlers, models, migrations and specs. Modules register their API routes and
navigation through Core's registries, so adding one changes nothing in Core.

| Module | Holds |
| --- | --- |
| `core` | Tenancy, users, roles, permissions, auth, API boundary, audit log |
| `clients` | People and organisations, contacts, conflict check |
| `matters` | Matters, stages, parties, court details, assigned staff |
| `documents` | Uploads, versions, storage, templates |
| `calendar` | Tasks, hearings, deadlines, reminders |
| `billing` | Time entries, expenses, invoices, payments, trust ledger |
| `notes` | Notes and activity timeline |
| `reports` | Reports across matters and billing |
| `notifications` | Email and SMS |

## 6. Delivery groups

| Group | Delivers |
| --- | --- |
| 1 | Project skeleton: API shell, health endpoint, Vue + PrimeVue shell, docs |
| 2 | Tenancy: `firms`, `firm_domains`, `TenantContext`, resolver (ported from myCFCMS). See [tenancy.md](tenancy.md) |
| 3 | Users, roles, permissions, token sign-in, `ApiHandler`, change log. See [access-and-api.md](access-and-api.md) |
| 4 | Vue sign-in, session handling, firm and user admin screens |
| 5+ | Clients, matters, documents, calendar, billing, in that order |
