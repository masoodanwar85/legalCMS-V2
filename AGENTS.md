# AGENTS.md

Instructions for AI coding agents working in this repository. Written for an
agent that has not seen this codebase before.

If you read nothing else, read **[Traps](#traps)**. They were each learned the
hard way in myCFCMS, which this project follows.

## What this is

A multi-tenant legal practice management system: one application and one MySQL
database serving many law firms. Each firm manages its own clients, matters,
documents, calendar and billing.

- `/` (repo root): the API. ColdBox 8 (HMVC) on Adobe ColdFusion 2025, run with
  CommandBox. Tiered layout: `app/`, `public/` (webroot), `lib/`.
- `/web`: the front end. Vue 3 + Vite + TypeScript + PrimeVue. It is a client of
  the REST API like any other. There are no server-rendered screens.

Decisions and the alternatives rejected are in
[docs/architecture/overview.md](docs/architecture/overview.md).

## Commands

```bash
# API
# MySQL 8 runs locally (not in Docker) on 3306. Create the database once:
mysql -u root -p -e "CREATE DATABASE legalCMS_V2 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
box install                 # dependencies; writes .env from .env.example
box migrate up              # apply migrations
box server start            # ColdBox on http://127.0.0.1:8600

# Front end
cd web && npm install
npm run dev                 # Vite; proxies /api to 127.0.0.1:8600
npm run build               # type-check + production build
npx vitest run              # unit tests
npm run lint
```

CFML tests run over HTTP, not from the CLI:

```
/tests/runner.cfm                                              # everything
/tests/runner.cfm?reporter=text&bundles=tests.specs.unit.X     # one bundle
```

## Non-negotiables

**Work is delivered in numbered Groups, reviewed one at a time.** Implement only
the group or item that was asked for. When something outside it looks necessary,
say so and leave it. Speculative code has to be unpicked.

**Stop after each task.** When the requested group or item is done, report what
changed, which tests ran and their actual results (including failures and
skips), and stop. Do not start the next group, module or follow-up on your own;
wait for it to be asked for.

**Financial postings are atomic, balanced, immutable and idempotent.** A posting
(invoice issue, payment, trust receipt, transfer or journal) is written in one
transaction with its audit entry, its debits equal its credits, and posting the
same request twice records it once. A posted entry is never edited or deleted:
a correction is a separate reversing or adjusting entry that references it.
Balances are derived from postings, never stored as an editable figure.

**AI output is a proposal, never a decision.** Anything an AI feature produces
(extracted data, a draft, a suggested task or time entry) is saved as a proposal
that a person reviews and accepts. AI never clears a conflict, approves a
document, posts to a ledger or disposes of a record.

**Never invent a legal requirement.** Where behaviour depends on a statute,
court rule or conduct rule (NSW or otherwise) that has not been given, ask, or
leave it configurable and say so. Do not encode a guessed deadline, form,
threshold or obligation as if it were law. Keep real client data out of code,
seeds and test fixtures.

**Every firm-owned row carries `firm_id`, and the firm comes from one place.**
`TenantContext` is the only answer to "which firm is this request for?". A
repository never takes a firm id from the request body or query string.

**Business logic lives in services.** Handlers read the request, call a service,
and render JSON. A service renders nothing and knows nothing about HTTP.

```
Request -> Handler -> Service -> Repository (qb) -> Database
```

**Core never depends on a feature module.** `app/modules/core` holds
infrastructure; feature modules depend on it and it never depends on them.
Where Core needs something a module owns, it goes through a registry the module
registers with in its own `onLoad`.

**Permissions fail closed.** An API action with no declared permission is
refused. Forgetting to declare one must never read as "public".

**One response envelope.** Every API response is `{"data":…,"meta":…}` or
`{"error":{"code":…,"message":…}}`. The Vue client (`web/src/api/client.ts`)
relies on it.

**Every write is audited.** Once the change log lands (Group 3), every API write
records a before/after snapshot. A legal system has to be able to say who
changed what, and when.

**The user guide and feature checklist stay in step.** A change that adds,
removes or changes a feature or a screen updates, in the same commit, its page
in `docs/user-guide/` and its item and the changelog in `docs/FEATURES.md`.

## Testing

- Integration specs write real rows. **Migrations must have run.**
- Throwaway fixtures are prefixed **`zzt-`** and torn down with
  `DELETE FROM firms WHERE slug LIKE 'zzt-...%'`; the cascade from `firms` is
  what makes teardown reliable.
- Every module that adds an endpoint adds a spec proving **firm A cannot read or
  change firm B's rows** through it.
- Assert on what must **not** happen, not only on what must.
- When a spec fails because a fixture is unrealistic, fix the fixture, not the
  assertion.

## AI tooling in this repo

| File | For |
| --- | --- |
| `AGENTS.md`, `web/AGENTS.md` | The rules. Every other file points here. |
| `CLAUDE.md`, `.cursor/rules/`, `.github/copilot-instructions.md` | Pointers to `AGENTS.md` for each tool |
| `.claude/rules/*.md` | Path-scoped rules: CFML, API, migrations, Vue, tests |
| `.claude/agents/` | `tenant-isolation-reviewer`, `cfml-reviewer` |
| `.claude/skills/new-module/` | The recipe for adding a feature module |
| `.claude/settings.json` | Allowed commands; `.env` is unreadable |

When a rule changes, change it in `AGENTS.md` or the matching `.claude/rules/`
file, never in a pointer.

## Traps

**After changing a singleton or a `ModuleConfig.cfc`, reinitialise:**
`/healthcheck?fwreinit=1`. Services are WireBox singletons and the API route
table is built once at framework load. Skip this and correct code behaves like
the old code — the most expensive failure mode here, because nothing errors.

**The elvis operator falls through on any falsy value, not just null.**
`rc.flag ?: true` returns `true` when `rc.flag` is `false`. For a boolean or a
date, test `structKeyExists()` / `isNull()` separately. This has caused real
bugs more than once.

**CFML names are case-insensitive, so a constant can collide with an injected
property.** `variables.SEQUENCES` and `property name="sequences"` are the same
variable, and injection overwrites the constant. The service then fails in
ways that look unrelated. Give constants names that no property uses, such as
`SEQUENCE_DEFAULTS`.

**`client` is a ColdFusion scope.** Do not name a variable `client` (or
`session`, `application`, `server`, `request`, `cookie`): use `found`, `record`
or `clientRecord`.

**A method with no route throws in a test request.** A real request answers
405, but `this.request()` throws, and the exception differs by route. Assert
it with a bare `toThrow()`, not a message regex.

**`isNull()` on a missing struct key raises on Adobe** rather than answering
true. Use `structKeyExists()`.

**A missing struct key raises on a bracket lookup** too — `s[ k ] ?: x` does not
save you. `structKeyExists()` first.

**You cannot mix positional and named arguments** in one call. ACF rejects it
outright. This bites in TestBox: `it( "title", function(){}, skip = x )` will
not compile — name all four.

**A local variable cannot reuse an argument's name.** `var total = ...` inside a
function with a `total` argument is rejected.

**Arrays are passed by value; structs by reference.** A private method that
appends to `arguments.someArray` appends to a copy. Return the array and have
the caller reassign it. This silently broke the SEO crawl queue once, and the
struct beside it worked perfectly, which made it harder to see.

**Unqualified BIF names win over your own methods.** A method named `isImage()`
called unqualified from inside its own component resolves to the ColdFusion
built-in, which then fails validation and takes the component out of WireBox
entirely.

**ACF rejects a member call chained off a parenthesised elvis expression.**
`( a.b ?: [] ).map( ... )` will not compile. Assign first.

**A multipart request body is a byte array on ACF.** `trim()` on one throws.

**`reFind( ..., returnSubExpressions = true )` returns `len` and `pos` as
arrays**, not numbers. `code.len` used as a boolean throws.

**`cgi` is empty inside `cfthread`.** Anything derived from the request — the
host, the port, the scheme — must be resolved on the request thread and passed
in.

**qb binds an empty string as NULL.** For an empty `path`, which is a real
value here (the home page), bind explicitly with `null : false`.

**Never name a request field `method`.** In a ColdBox test request (and
anywhere the framework sets it) `rc.method` is the HTTP method, so a body field
called `method` arrives as "POST". Name it for what it is: `consentMethod`,
`verificationMethod`.

**Never call `.abs()`, `.round()`, `.max()` or another CFML number member
function on a `java.math.BigDecimal`.** ACF sends it to its own member
function, which returns a double, so `amount.abs().compareTo( x )` throws a
ClassCastException. Compare against the bound and its negative instead; Java
methods with no CFML namesake (`add`, `setScale`, `compareTo`) are fine.

**`thread.status` is read-only inside `cfthread` on ACF.** Use another name
for a value a thread hands back.

**ACF will not compile a ternary with `>` or `<` inside `#...#` in a string.**
`"Stage #x > 0 ? a : b#"` fails the whole component at compile time, and the
error names the spec that loaded it, not this file. Work the value out into a
local variable first and interpolate that.

**MySQL limits how many tables one cascade may touch.** Deleting a firm that
holds matters in one `DELETE FROM firms` can fail with "Foreign key cascade
delete/update exceeds max tables limit of 30", because rows are reached from
the firm along many key paths. Spec cleanups delete the module's main rows
(matters) first, then the firm.

**Migrations have no application context.** A migration cannot reach WireBox or
any service; it is raw SQL. Where that forces a definition to be duplicated, add
a spec asserting the copies agree.

## Comments

Match the surrounding density, which is high — but only for the **why** the code
cannot show: a trade-off, a rejected alternative, a bug this shape prevents.
Never narrate what the next line does. If a comment would only restate the code,
leave it out.

