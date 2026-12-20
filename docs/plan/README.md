# Product plan (from the ChatGPT planning pack)

These files were copied unchanged from the ChatGPT planning pack (`chatgpt/` in
the working copy, 14 December 2026). They describe the domain and the full
product. They are **reference material, not rules**: where they disagree with
`AGENTS.md` or `docs/architecture/`, those win. Where the plan needs changing,
see [REVIEW.md](REVIEW.md).

The pack was written before any code existed, so it still talks about choosing
a CFML engine and a "T000" first task. Those decisions are made: ColdBox 8 on
Adobe ColdFusion 2025, MySQL 8, Vue 3 + PrimeVue, delivered in numbered Groups.

## What is here

| Folder | Contents | Use it for |
| --- | --- | --- |
| [knowledge/](knowledge/) | 30 chapters on Australian/NSW practice, from the court system to trust accounting | Understanding a domain before designing its group |
| [modules/](modules/) | 50 one-page module specs (A01 to G06): rules, candidate tables, one acceptance test | The starting point for each group's spec |
| [architecture/](architecture/) | Database, financial, security and AI architecture; module list and dependencies | Table names, money rules, cross-module order |
| [business/](business/) | Product vision, requirements per module, domain summary, MVP | Scope questions |
| [standards/](standards/) | API, coding, testing and UI conventions | Checking a group's design |
| [compliance/](compliance/) | Register of NSW/Commonwealth rules still to verify | Anything regulated: trust, AML, retention |
| [commercial/](commercial/) | Target market, pricing ideas, pilot plan | Not needed for building |

Every table the plan names, with what is built and which group adds it, is in
[TABLES.md](TABLES.md).

## Not copied, and why

- `AGENTS.md`, `CLAUDE.md`, `.cursor/rules/project.mdc`: conflict with ours.
  Their useful rules are now in our `AGENTS.md`.
- `APPLICATION_ARCHITECTURE.md`, `ADR-001.md`: superseded by
  `docs/architecture/overview.md`; their open questions are settled.
- `PROJECT_STATUS.md`, `CURRENT_TASK.md`, `ROADMAP.md`, `TASK_TEMPLATE.md`,
  `backlog/*`: replaced by our Groups. The backlog cards repeat the module specs.
- `MASTER_DOCUMENT.md`, `CONVERSATION_RECONSTRUCTION.md`, the zip: the same
  content again, joined into one file or summarised.

## How the 50 plan modules map to our code modules

The plan's 50 modules are areas of work, not code modules. One developer does
not need 50 `ModuleConfig.cfc` files. Proposed mapping (see REVIEW.md, item 3):

| Code module | Plan modules |
| --- | --- |
| `core` (built) | A01 firms and offices, A02 staff, A03 users and access, D03 audit |
| `setup` | A06 configuration (jurisdictions, practice areas, matter types, numbering) |
| `clients` | A04 contacts, A05 clients, B01 intake, B02 conflicts |
| `matters` | B03 engagement, B04 matters, B05 workflow, B11 court proceedings, B12 closure |
| `calendar` | B06 tasks, B07 deadlines |
| `documents` | B08 documents, B09 document automation |
| `notes` | B10 communications and file notes |
| `billing` | C01 costs agreements, C02 time, C03 disbursements, C04 invoices and payments |
| `trust` | C05 trust accounting (separate on purpose: see REVIEW.md) |
| `estates` | E01 wills, E02 probate, E03 estate administration |
| `notifications` | A07 |
| `reports` | F03 reporting, F05 dashboard |
| later | A08 integrations, C06 office accounting (Xero/MYOB), D01/D02/D04 governance, E04 to E09 practice areas, F01 portal, F02 CRM, F04 research, G01 to G06 AI |
