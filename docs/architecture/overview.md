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
| `core` | Tenancy, users, roles, permissions, auth, API boundary, audit log, offices, departments, job titles, staff, practising certificates ([staff.md](staff.md)) |
| `clients` | People and organisations, contacts, intake, conflict check. Contacts and clients built: see [clients.md](clients.md). Intake, conflict checks and identity built: see [intake.md](intake.md) |
| `matters` | Engagement, matters, parties, closure. Matters, their people, links, setup, timeline and walls built in group 8: see [matters.md](matters.md). Engagement and closure built in group 14: see [engagement-and-closure.md](engagement-and-closure.md) |
| `workflow` | Workflow templates and versions, workflows on matters, tasks, dependencies, checklists, approval, reminders and escalation. Built in group 9: see [workflow.md](workflow.md) |
| `documents` | Uploads, versions, private storage, malware scan, approval of an exact version; templates, clauses and generation. Built in group 11: see [documents.md](documents.md) |
| `communications` | Emails saved from .eml and .msg files, phone calls and file notes of a matter. Plan module B10: see [communications.md](communications.md) |
| `imports` | A firm's existing contacts, clients and open matters from an Excel template, previewed, imported all or nothing, and undone while untouched. See [imports.md](imports.md) |
| `calendar` | Calendar events, legal deadlines with source, verification and revisions, court proceedings, hearings, orders, filing and service. Built in group 10: see [calendar.md](calendar.md) |
| `setup` | Jurisdictions, practice areas, matter types, numbering. Built in group 5: see [setup.md](setup.md) |
| `billing` | Rates, charging rules, estimates, disclosures and costs agreements; time, timers, disbursements, invoices, credit notes and payments. Built in group 12: see [billing.md](billing.md) |
| `trust` | Trust accounts, ledgers, receipts, payments, transfers, authorities, reconciliation and statements. Built in group 13, not yet for real trust money: see [trust.md](trust.md) |
| `estates` | Wills, safe custody, probate and estate administration. Built in group 15: see [estates.md](estates.md) |
| `ai` | AI providers with each firm's own keys, and the gateway every AI feature will call. Providers built (G01, first part): see [ai.md](ai.md) |
| `notes` | Notes and activity timeline |
| `reports` | Unpaid bills by age, time per person and matters by status, with Excel files. First part of F03 built: see [reports.md](reports.md) |
| `notifications` | Email and SMS |

## 6. Delivery groups

| Group | Delivers |
| --- | --- |
| 1 | Project skeleton: API shell, health endpoint, Vue + PrimeVue shell, docs |
| 2 | Tenancy: `firms`, `firm_domains`, `TenantContext`, resolver (ported from myCFCMS). See [tenancy.md](tenancy.md) |
| 3 | Users, roles, permissions, token sign-in, `ApiHandler`, change log. See [access-and-api.md](access-and-api.md) |
| 4 | Vue sign-in, session handling, firm and user admin screens |
| 5 | Setup data: staff and firm structure (in Core), practice areas, matter types, numbering, jurisdictions. See [staff.md](staff.md) and [setup.md](setup.md) |
| 6 | Contacts and clients. See [clients.md](clients.md) |
| 7 | Intake, conflict checks and identity. See [intake.md](intake.md) |
| 8 | Matters, opened from cleared enquiries, with ethical walls. See [matters.md](matters.md) |
| 9 | Workflow templates and tasks, with dependencies, approval, reminders and escalation. See [workflow.md](workflow.md) |
| 10 | Calendar, legal deadlines and court proceedings. See [calendar.md](calendar.md) |
| 11 | Documents, versions and approval; templates, clauses and generation as .docx and PDF. See [documents.md](documents.md) |
| 12 | Billing: costs, time, disbursements, invoices and payments (plan C01 to C04). See [billing.md](billing.md) |
| 13 | Trust accounting (plan C05), not for real trust money until assessed and reviewed. See [trust.md](trust.md) |
| 14 | Engagement and closure (plan B03 and B12). See [engagement-and-closure.md](engagement-and-closure.md) |
| 15 | Wills and estate planning, probate, estate administration (plan E01 to E03). See [estates.md](estates.md) |
| later | Trust in production, after the Law Society assessment and a specialist review. Until then a firm's existing system stays authoritative for trust money |

**Decided 15 December 2026: the first product is a wills and estates add-on**
that runs beside a firm's existing practice management system, as the plan
proposes. Billing and trust accounting are not dropped; they come after the
estates work.

The product plan these come from, including a 50-area module breakdown and
the domain background, is in [docs/plan/](../plan/README.md). Where it and this
file disagree, this file is the decision; [REVIEW.md](../plan/REVIEW.md) lists
the differences.

**Trust accounting is its own module, not part of billing.** It is regulated:
its own ledgers and three-way reconciliation, every posting balanced,
immutable and idempotent, and no real client money until the applicable Law
Society assessment and a specialist review. Billing asks it for an authorised
trust-to-office transfer and nothing else. Office accounting (the firm's own
general ledger) stays in Xero or MYOB through an integration.
