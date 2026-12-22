# Architecture documents

For developers. To learn to use the software, read the
[user guide](../user-guide/README.md). What is built and what is not is in
[FEATURES.md](../FEATURES.md).

Start with [overview.md](overview.md). Each module, and each group that built
part of Core, has its own document. It covers the tables, the decisions behind
them, the endpoints and permissions, the screens, the tests, and what is
deliberately not built yet.

| Document | Module | What it covers |
| --- | --- | --- |
| [overview.md](overview.md) | all | Stack, modules, rules every module follows, and the delivery groups |
| [tenancy.md](tenancy.md) | `core` | Firms, firm domains and settings, and how a request is tied to one firm (group 2) |
| [access-and-api.md](access-and-api.md) | `core` | Users, roles, permissions, sign-in tokens, the API boundary, field errors and stale edits (group 3) |
| [admin-screens.md](admin-screens.md) | web | Sign-in and the admin screens for users, roles and the firm (group 4) |
| [staff.md](staff.md) | `core` | Offices, departments, job titles, staff and practising certificates (group 5) |
| [setup.md](setup.md) | `setup` | Jurisdictions, practice areas, matter types and subtypes, and matter and client numbering (group 5) |
| [clients.md](clients.md) | `clients` | Contacts, their details, names and relationships, and clients (group 6) |
| [intake.md](intake.md) | `clients` | Enquiries, conflict checks and decisions, consultations, identity checks and authorities to instruct (group 7) |
| [matters.md](matters.md) | `matters` | Matters opened from cleared enquiries: clients, team, other people, linked matters, stages, groups, custom fields, the timeline and ethical walls (group 8) |
| [engagement-and-closure.md](engagement-and-closure.md) | `matters` | Engagement scope and each client's acceptance, client instructions, closing checks from every module, the history of closings and reopenings (group 14), retention periods and legal holds |
| [workflow.md](workflow.md) | `workflow` | Workflow templates with versions, stages and steps; workflows started on matters; tasks with dependencies, checklists, approval, reminders and escalation (group 9) |
| [calendar.md](calendar.md) | `calendar` | Calendar events; legal deadlines with their source, second-person verification and revision history; court proceedings with parties, listings and adjournments, orders and obligations, filing and service (group 10) |
| [documents.md](documents.md) | `documents` | Documents of a matter in private storage, versions never changed, malware scan, approval of one exact version; templates and clauses with approved text, generation as .docx and PDF, reproducible regeneration (group 11) |
| [communications.md](communications.md) | `communications` | Emails saved from their files, phone calls and file notes of a matter; corrections and withdrawal instead of edits; reading .eml and .msg (B10) |
| [billing.md](billing.md) | `billing` | Staff rates, charging rules, cost estimates, disclosures and agreements; time entries and timers, adjustments and write-offs; disbursements; draft and issued invoices, credit notes, payments and allocation, with idempotent issue and payment (group 12) |
| [trust.md](trust.md) | `trust` | General trust accounts, a ledger per person per matter, numbered receipts, payments and transfers on written authorities, reversals, monthly reconciliation reviewed by a second person, statements; not yet for real trust money (group 13) |
| [estates.md](estates.md) | `estates` | Wills with approval and signing, the safe custody register, estates with their probate applications and grants, assets, debts, checked entitlements, distribution plans, and the estate's double-entry account (group 15) |
| [imports.md](imports.md) | `imports` | Bringing a firm's contacts, clients and open matters in from an Excel template: preview, duplicates, one all-or-nothing import, undo while untouched (A01.11) |
| [reports.md](reports.md) | `reports` | Unpaid bills by age, time per person and matters by status, on screen and as Excel files (F03, first part) |
| [ai.md](ai.md) | `ai` | AI providers with each firm's sealed keys, the three wire protocols, and the gateway that tries enabled providers in order (G01, first part) |

The plan these follow is in [../plan/](../plan/README.md). When a new module
is built, add its document here, and link it from the modules table in
overview.md.
