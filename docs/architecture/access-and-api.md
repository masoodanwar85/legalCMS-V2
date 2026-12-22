# Users, roles, sign-in and the API boundary (Group 3)

Who someone is, which firm they belong to, what they may do there, and how
every API request is checked. Ported from myCFCMS (access control, API tokens,
change log) with one change: there are no server-rendered screens, so signing
in issues an API token instead of starting a session.

Read [tenancy.md](tenancy.md) first.

---

## 1. Decisions

- **A user belongs to exactly one firm** (`users.firm_id`), except the platform
  **super admin**, who belongs to none and can sign in on any firm's host.
- **Roles are per firm; permissions are global.** A permission such as
  `users.create` is defined by the code that enforces it; which people get it is
  each firm's business.
- Every firm starts with two roles (`RoleService.seedDefaultRolesForFirm`):
  - `owner`: every permission, including ones modules add later.
  - `staff`: read-only on Core (`firm.view`, `users.view`, `roles.view`).
    Feature modules widen it as they arrive.
- **One credential type: the bearer token.** The Vue app's sign-in and any
  integration both use API tokens, checked in one place.

## 2. Tables

| Migration | Tables |
| --- | --- |
| `2026_12_13_130000_create_access_tables` | `users`, `roles`, `permissions`, `user_roles`, `role_permissions` |
| `2026_12_13_130100_seed_core_permissions` | Core's permission catalogue (`firm.*`, `users.*`, `roles.*`) |
| `2026_12_13_140000_create_api_tokens` | `api_tokens`: SHA-256 hash only, prefix, firm, user, expiry, revocation |
| `2026_12_13_140100_create_api_change_log` | `api_change_log`: before/after JSON for every API write |
| `2026_12_28_100200_create_password_resets` | `password_resets`: SHA-256 of the link's token, firm, user, expiry, use |
| `2026_12_28_100100_mark_sign_in_tokens` | `api_tokens.is_sign_in`: a person's sign-in, as opposed to an integration token |
| `2026_12_28_100000_create_two_step_tables` | `user_two_step` (encrypted secret), `user_recovery_codes` (SHA-256), `auth_challenges` |
| `2026_12_29_100000_create_notification_tables` | `notification_preferences` (email reminders on or off), `notification_deliveries` (one per reminder per person, for sending once) |

Emails are unique per firm, not globally: the same person can work for two
firms with two separate accounts.

## 3. Sign-in

| Request | Permission | Returns |
| --- | --- | --- |
| `POST /api/v1/auth/login` `{ email, password }` | none | `{ user, permissions, token, expiresAt }` |
| `GET /api/v1/auth/me` | any valid token | `{ user, permissions, firm }` |
| `POST /api/v1/auth/logout` | any valid token | 204; revokes that token only |

- The firm comes from the host. A user of one firm cannot sign in on another
  firm's address, and a token issued on one firm is refused (403) on another.
- Wrong password, unknown email and deactivated account all give the same 401,
  so nobody can discover who works at a firm.
- Sign-in tokens last `signInTokenMinutes` (core module setting, default 720,
  i.e. 12 hours). Refresh tokens are deliberately left for Group 4, where the
  Vue app decides how it stores them.
- Tokens are `lcms_` plus 64 hex characters, BCrypt is used for passwords
  (`passwordWorkFactor`, default 12), and only a token's hash is stored.

### Two-step sign-in (A03.6)

| Request | Permission | Returns |
| --- | --- | --- |
| `POST /api/v1/auth/login` | none | as above, or `{ twoStep: "two_step"\|"setup", challenge, expiresAt }` and no token |
| `POST /api/v1/auth/two-step` `{ challenge, code \| recoveryCode }` | none | as a sign-in |
| `POST /api/v1/auth/two-step/setup` `{ challenge }` | none | `{ secret, uri }` (firm requires two-step) |
| `POST /api/v1/auth/two-step/confirm` `{ challenge, code }` | none | as a sign-in, plus `recoveryCodes` |
| `GET /api/v1/profile` | any valid token | `{ user, twoStep }` |
| `POST /api/v1/profile/two-step/setup`, `/confirm` `{ code }`, `/disable` `{ password }` | any valid token | |
| `POST /api/v1/users/:id/reset-two-step` | `users.update` | the user |
| `GET`/`PUT /api/v1/security-settings` `{ requireTwoStep }` | `firm.view` / `firm.settings.manage` | |

- TOTP, RFC 6238: SHA-1, 6 digits, 30 s, one step of drift either way
  (`TotpService`). The step of the last accepted code is stored, and a code is
  accepted only for a later step, in one `UPDATE`, so no code works twice.
- The secret is AES-256-GCM under `TWO_STEP_ENCRYPTION_KEY` (`SecretBox`).
  Without the key, setting up is refused (503 `two_step_unavailable`).
- A challenge is 32 random bytes, stored as SHA-256, bound to the firm, single
  use, 5 minutes (15 to set up), spent after 5 wrong codes. It is not a token:
  `ApiHandler` never accepts it.
- After 10 wrong codes in 30 minutes, across all of a person's challenges,
  signing in answers 429 `too_many_requests` until the half hour has passed,
  so having the password is not enough to keep guessing.
- The QR code is drawn in the browser (`qrcode` npm package). The secret goes
  nowhere else.
- Integration tokens are issued by an admin, not by signing in, and are not
  affected.

### Sign out when idle (A03.7)

- `ApiTokenService.resolve()` refuses, and revokes, a sign-in token
  (`is_sign_in`) whose `last_used_at` (or `created_at`) is older than the
  firm's `security.idle_minutes` (default 30, allowed 5 to 240; anything else
  stored reads as 30). Integration tokens are never idle-ended.
- `/auth/me` returns `idleMinutes`. The Vue app (`src/session/`) keeps the
  time of the last activity in localStorage, shared by every tab: it warns a
  minute before the limit, signs every tab out at it, and calls `/auth/me`
  every few minutes while someone is working so the server's clock does not
  run out first.

### Passwords (A03.8)

| Request | Permission | |
| --- | --- | --- |
| `POST /api/v1/auth/forgot-password` `{ email }` | none | Same 200 whatever the email; 429 after 10 a client in 15 minutes |
| `POST /api/v1/auth/reset-password` `{ token, password }` | none | 422 `invalid_link` when unknown, used, expired or another firm's |
| `POST /api/v1/profile/password` `{ currentPassword, newPassword }` | any valid token | Ends the user's other sign-ins |

- A link's token is `lcmr_` plus 64 hex characters, stored as SHA-256, bound
  to the firm, an hour long, single use; using one spends every other open
  link of that person. At most three are sent to one person an hour.
- A reset revokes every sign-in token of the person; integration tokens and
  two-step are kept. Super admins (no firm) cannot use it.
- `MailService` (Core) sends with `cfmail` from `SMTP_*` settings; in
  development without SMTP it logs the message instead. See
  [docs/setup.md](../setup.md).

### Exporting a firm (A01.10)

| Request | Permission | |
| --- | --- | --- |
| `GET /api/v1/firm-exports` | `firm.export` | The firm's last 20 exports, newest first, so each holder sees who exported what; `canDownload` marks the caller's own |
| `GET /api/v1/firm-exports/:id` | `firm.export` | 404 when another firm's |
| `POST /api/v1/firm-exports` | `firm.export` | 202; 409 while one of the firm's is still pending or running; 422 when an ethical wall keeps the caller out of any matter |
| `GET /api/v1/firm-export-files/:id` | `firm.export` | The ZIP; 404 unless the caller asked for it, it is ready and not expired; 422 if a wall now keeps them out of a matter |

- `FirmExportService.build` runs in a `cfthread`. It finds every table with a
  `firm_id` column in `information_schema`, so a new module's tables are
  included without a change here, and writes each as `tables/<name>.json`,
  1,000 rows a page. JSON is written by hand so ids and amounts stay text.
- Left out: the tables `auth_challenges`, `password_resets` and
  `firm_exports`, and any column named like `password_hash`, `token_hash`,
  `code_hash`, `secret_encrypted`, or holding `secret` or `password` as a
  word. Tables without a `firm_id` (two-step secrets, recovery codes) are never
  read.
- Files come from providers registered with `FirmExportRegistry`. The
  documents module's (`DocumentService.exportableFiles`) lists its
  `stored_files` rows and keeps only those `FileScanner.mayServe` allows, so
  an export never carries a file a download would refuse.
- A module can refuse an export to a person through
  `FirmExportRegistry.registerGuard`. Matters refuses anyone a wall hides a
  matter from (owners included), as the export would otherwise get round it.
- An export still `pending` or `running` after two hours died with its thread
  (a restart mid-build): it no longer blocks a new one, and the hourly task
  marks it `failed`.
- The ZIP lives under `storage/exports/firm/<id>/`. A scheduled task deletes
  expired files hourly and marks them `expired`. Create and download are
  written to the change log.

### Reminder emails (A07)

| Endpoint | Permission | Notes |
| --- | --- | --- |
| `PUT /api/v1/profile/notifications` | signed in | `{ emailReminders }`, the caller's own; `GET /api/v1/profile` returns it with `emailAvailable` |

- Core sends, and cannot know what a task or deadline is, so modules register
  a source with `ReminderRegistry` from `onLoad` (`TaskReminders@workflow`,
  `DeadlineReminders@calendar`, `CertificateReminders@core`,
  `IdentityReminders@clients`). A source lists a firm's reminders due on a
  local day, each with a key naming its date and the users it is for, having
  already left out anyone a matter's wall hides it from.
- `ReminderEmailService.run` is scheduled hourly. Per active firm, from
  `REMINDER_EMAIL_HOUR` in the firm's time zone, it drops users who are
  inactive, of another firm, without the source's permission or opted out,
  and sends each person one email with what has not been sent.
- Once: `notification_deliveries` is unique on (firm, user, channel, key). A
  row is claimed by a conditional UPDATE to `sending`, so two runs or two
  servers cannot both send it; a failed send is retried up to five times; a
  claim left over an hour (a crash mid-send) can be taken again.
- A source for something with a lead time works out with `DueStage@core` which
  step (60, 30, 7 days, overdue) a date has reached. The step is in the key, so
  each is emailed once, and a run missed for days sends only the latest.
- Sources registered with `onDashboard` also answer `GET /api/v1/renewals` (any
  signed-in user, their own only) for the dashboard, whether or not that person
  gets emails.
- An opted-out person gets no delivery rows, so turning emails back on sends
  what is due from then, not a backlog.

### Reading the change log (D03.2)

| Endpoint | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/change-log` | `audit.view` | Paged, newest first. `userId`, `resourceType`, `resourceId`, `action`, `from`, `to` (days in the firm's time zone) |
| `GET /api/v1/change-log/:id` | `audit.view` | One entry with `before` and `after` |
| `GET /api/v1/change-log-choices` | `audit.view` | People and kinds to filter by, the time zone, and `limited` |

- The log holds copies of records, so it must hide what they would. Someone with
  no matter hidden from them reads everything. For anyone else,
  `ChangeLogAccess@core` keeps an entry only if its type is registered as never
  about a matter (`registerOpen`), or as naming its one matter in every snapshot
  (`registerMatterTypes`) and neither snapshot names a hidden one, by id, number
  or title. Anything else is withheld.
- **A module that logs a new `resource_type` should register it.** Forgetting
  hides those entries from walled users; it never leaks them.
- The rule is in the SQL, not applied to a fetched page, so counts and paging
  give nothing away.
- `audit.view` shows records the role may not otherwise open. That is what it is
  for, and why only owners start with it.

## 4. The API boundary: `ApiHandler`

Every API handler extends `core.models.api.ApiHandler`, which on every request:

1. answers 404 `unknown_firm` if the host is not a firm;
2. merges a JSON body into `rc` (and makes PATCH/PUT bodies work at all);
3. requires a bearer token unless the action is in `variables.publicActions`;
4. refuses an unknown, revoked or expired token, a deactivated user or an
   inactive firm, all with the same 401;
5. refuses a token from another firm with 403 `wrong_firm`;
6. checks the action's declared permission. **An undeclared action is refused.**
   `"$authenticated"` declares "any valid token".

Responses are `{ data, meta }` or `{ error: { code, message } }`. Lists put
`page`, `perPage`, `total`, `totalPages` and `hasNext` in `meta`. A row from
another firm answers 404, exactly like one that does not exist.

A refusal about particular fields adds `fieldErrors`, field name to message,
so a form shows each message beside its input:

```json
{ "error": { "code": "invalid", "message": "...", "fieldErrors": { "email": "..." } } }
```

Firms, users and roles carry a `version` that goes up on every save. A PATCH
may send back the version it was made against; if the record has been saved
since, the answer is 409 `stale` and nothing changes. The repository applies
the update `WHERE version = ?`, so two saves from the same version cannot both
win even if they arrive together. A PATCH without `version` is applied as
before, for integrations; the Vue app always sends it.

Every write calls `recordChange( prc, action, type, id, before, after )`, which
lands in `api_change_log` with the user and token. Recording never fails the
request: the change has already happened.

A financial posting is the exception. Its handler passes `auditor( prc )` to
the service, which calls it inside the posting's own transaction. If the entry
cannot be written the posting is rolled back and the answer is 500, so there
is never a posting without its entry. Do not wrap a service call in a
transaction from the handler instead: the checks that re-read a row under its
lock would then read an older snapshot.

## 5. Adding an endpoint

Modules register resources in their `onLoad`; Core does the same for users:

```cfml
wirebox.getInstance( "ApiRouteRegistry@core" )
    .resource( name = "users", module = "core", handler = "UsersApi", only = "index,show,create,update" );
```

`ApiRouteInterceptor` turns the registry into routes once every module has
loaded. See `.claude/skills/new-module/SKILL.md` for the full recipe.

## 6. Local development

`resources/database/seeds/DemoFirms.cfm` creates `owner@demo.localhost` and
`owner@second.localhost` with the password `demo-password-123`:

```bash
curl -s -X POST http://demo.localhost:8600/api/v1/auth/login \
     -H "Content-Type: application/json" \
     -d '{"email":"owner@demo.localhost","password":"demo-password-123"}'
```

## 7. Specs

| Spec | Proves |
| --- | --- |
| `tests/specs/integration/api/ApiBoundarySpec.cfc` | 401/403/404 rules, fail closed, cross-firm 404, wrong-firm token, one error shape |
| `tests/specs/integration/api/AuthApiSpec.cfc` | Sign-in, identical failures, no cross-firm sign-in, `/me`, sign-out of one session |
| `tests/specs/integration/api/ApiTokenSpec.cfc` | Token issue, hashing, expiry, revocation, deactivated users |
| `tests/specs/integration/api/ChangeLogSpec.cfc` | Writes logged with user and token; reads and refusals are not; per firm |
| `tests/specs/integration/auth/AccessPersistenceSpec.cfc` | Users, roles and grants in MySQL, including cross-firm role assignment |
| `tests/specs/unit/auth/*` | Password, user, role and authorization rules without a database |
