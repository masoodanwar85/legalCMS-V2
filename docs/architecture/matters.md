# Matters (plan module B04, with stages, custom fields, timeline and walls)

Group 8. The `matters` module, which depends on `core`, `setup` and `clients`.

A matter is opened from an enquiry, never from nothing (except when a firm
[imports its open matters](imports.md)): the enquiry must be
accepted (its conflict check cleared and decided by a lawyer) or already
converted. Opening converts an accepted enquiry on the way, so the
prospective clients become clients and then the matter's clients.

    enquiry: open ─accept─> accepted ─(open matter)─> converted
                                            │
                                            └─> matter: open <─> on hold
                                                        │  ▲
                                                     close reopen
                                                        ▼  │
                                                       closed

## Tables

Migration `2026_12_17_100000_create_matters_tables`. Every table has
`firm_id`. Links between the firm's own rows use composite `(x_id, firm_id)`
keys with `ON DELETE CASCADE`, so a row can never point into another firm and
deleting a firm takes everything with it. Optional links (practice area,
matter type, subtype, jurisdiction, stage, parent, group, enquiry,
responsible staff member) are single-column `SET NULL` keys, and the service
checks each belongs to the firm.

| Table | What it holds |
| --- | --- |
| `matters` | Number (unique per firm, from the firm's `matter` number sequence), title, description, practice area, type, subtype, jurisdiction, status (open, on hold, closed), stage, parent matter, group, the enquiry it came from, the responsible staff member, opened and closed dates, whether it is restricted. Versioned. |
| `matter_clients` | The matter's clients, one marked primary. Unique per matter and client. |
| `matter_participants` | Other contacts in the matter and their role: other party, other party's solicitor, barrister, expert, witness, beneficiary, executor, agent, referrer, other. A description and their reference. |
| `matter_team_members` | The firm's staff on the matter: responsible, supervisor, lawyer, paralegal, assistant, other. One row per staff member. |
| `matter_relationships` | Two related matters, stored once (lower id first). |
| `matter_groups` | Reporting groups (a referrer, a project). Unique name per firm. |
| `matter_stages` | Stages a matter moves through, for every matter or for one matter type, in order, switchable off. |
| `matter_custom_fields` | Extra fields the firm defines: a key (fixed once made), label, type (text, number, date, yes/no, choice), choices, required, order, for every matter or one type. |
| `matter_custom_values` | A matter's value for a field. Unique per matter and field. |
| `matter_events` | The timeline: when, what kind, a summary and body, who. Never edited or deleted. |
| `matter_access` | Ethical walls: a user allowed or denied on a matter, why, and who recorded it. Unique per matter and user. |

Not in the plan's inventory and added here: `matter_stages`,
`matter_custom_fields`, `matter_custom_values`, `matter_events` and
`matter_access`. `matter_participant_roles` is not built: the roles are a
fixed list checked by the database.

Permissions come from `2026_12_17_100100_seed_matter_permissions`.

## Decisions

- **Only from a cleared enquiry.** `POST /matters` needs an `enquiryId` whose
  enquiry is accepted or converted; anything else is refused. The title,
  practice area, matter type and responsible person default from the enquiry.
  A matter from an import has `origin` `import` and no enquiry.
  Opening is one transaction: convert if needed, number, insert, add the
  clients (the first is primary), the responsible person, the opener's access
  if restricted, custom values, and an "opened" timeline entry.
- **A matter is closed, never deleted.** The one exception is undoing an
  [import](imports.md) nobody has touched since. Closing sets the closed date;
  reopening clears it. Both go on the timeline, and both go through the closing
  checks and history in [engagement-and-closure.md](engagement-and-closure.md),
  never through a status edit.
- **At least one client.** Removing the last client is refused; removing the
  primary promotes the next.
- **One responsible person.** Making someone responsible moves whoever held
  it to lawyer.
- **Sub-matters cannot loop.** A matter cannot sit under itself or under one
  of its own sub-matters.
- **Stages follow the matter type.** A stage for another type is refused,
  and so is a stage that is switched off. Changing a matter's type drops a
  stage or subtype of the old type.
- **Custom values are checked by type** (number, date, yes/no, one of the
  choices). Required fields must be given when the matter is opened. A field
  that holds values cannot be deleted, only switched off.
- **Every change leaves a timeline entry**: status, stage, details, people,
  links, and notes typed by staff.
- **Ethical walls.** A deny keeps that user out. A restricted matter is seen
  only by users allowed on it. A user who is walled out gets a 404 for the
  matter and everything on it, and it is missing from lists, searches,
  parents, sub-matters and related matters, exactly as if it did not exist.
  Walls apply to the firm's owner too. Guards against locking everyone out:
  nobody can deny themselves, whoever restricts a matter is allowed on it
  first, and a restricted matter must keep at least one allowed user. Managing
  walls needs `matters.walls`, which the default staff role does not get.
  A walled-out user does not see even the id of a hidden parent, and cannot
  move a matter out from under it.
- **Held back from this group.** Engagement (B03) and closure (B12) came later,
  in group 14: see [engagement-and-closure.md](engagement-and-closure.md).
  Retention periods and legal holds came after it. An AML check at opening is
  still not built, because what it must record depends on AML/CTF
  obligations that have not been verified for this product. AUSTRAC's
  reforms bring lawyers providing certain designated services under the
  AML/CTF Act from 1 July 2026, but which services, and what a firm must do,
  is for the firm and its adviser; nothing here claims a matter is compliant.

## Endpoints

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/matters?q=&status=&clientId=&staffId=&page=` | `matters.view` | Paged summaries the caller may see |
| `GET /api/v1/matters/:id` | `matters.view` | The whole matter: clients, participants, team, parent, sub-matters, related, custom fields, latest 20 timeline entries |
| `POST /api/v1/matters` | `matters.manage` | `{ enquiryId, title, description?, practiceAreaId?, matterTypeId?, matterSubtypeId?, jurisdictionId?, stageId?, parentMatterId?, matterGroupId?, responsibleStaffId?, openedOn?, restricted?, customFields? }`; `restricted` counts only with `matters.walls` |
| `PATCH /api/v1/matters/:id` | `matters.manage` | Any of those (not `enquiryId`), `status` (`open` or `on_hold`), `version` |
| `POST /api/v1/matters/:id/restrict`, `.../unrestrict` | `matters.walls` | `{ version? }` |
| `POST /api/v1/matter-clients`, `DELETE .../:id` | `matters.manage` | `{ matterId, clientId, isPrimary? }` |
| `POST /api/v1/matter-participants`, `DELETE .../:id` | `matters.manage` | `{ matterId, contactId, role, description?, reference? }` |
| `POST /api/v1/matter-team-members`, `PATCH .../:id`, `DELETE .../:id` | `matters.manage` | `{ matterId, staffId, role }` / `{ role }` |
| `POST /api/v1/matter-relationships`, `DELETE .../:id` | `matters.manage` | `{ matterId, relatedMatterId, note? }` |
| `GET /api/v1/matter-events?matterId=&page=` | `matters.view` | Newest first |
| `POST /api/v1/matter-events` | `matters.manage` | `{ matterId, summary, body? }`, a note |
| `GET /api/v1/matter-access?matterId=` | `matters.walls` | |
| `POST /api/v1/matter-access`, `DELETE .../:id` | `matters.walls` | `{ matterId, userId, access: allow or deny, reason? }` |
| `GET/POST/PATCH/DELETE /api/v1/matter-stages`, `matter-groups`, `matter-custom-fields` | `setup.view` / `setup.manage` | |

The link endpoints answer a POST with the matter's list as it now stands.

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `matters.view`, `matters.manage` | yes | yes |
| `matters.walls` | yes | no |

## Screens

- **Matters** (menu: Matters): search by number, title or client; filter by
  status. A lock marks a restricted matter.
- **Open matter**: from an accepted or converted enquiry ("Open matter" on the
  enquiry page). Title, description, matter type, responsible person, opened
  date, restricted (with `matters.walls`) and custom fields.
- **Matter workspace**: a header and tabs, kept in the address as `?tab=`
  (`web/src/layouts/usePageTabs.ts`). What
  each tab holds, and who sees it, is `web/src/modules/matters/tabs.ts`; a new
  module's card goes on one of them. The Overview only reads. A tab's cards load
  on the first visit and then stay, so a half-written form survives a change of
  tab. A card shows its form only when asked, and exposes `start` for the header's
  **Add** menu to open it.
- **Stages and fields** (menu: Settings): stages, groups and custom fields.

Pick lists come from other modules' endpoints and only appear when the user
has that module's view permission.

## Tests

`tests/specs/integration/matters/MattersApiSpec.cfc` (17 specs): opening from
an accepted enquiry with its clients and team; refusing an open enquiry,
another firm's, and a missing title; listing and search; open and on hold, but
not closed by a status edit; parent loops refused; stages kept to their type; custom values
by type; a new type dropping the old stage and a switched-off stage refused;
clients (at least one, not another firm's); one responsible person;
participants and related matters; notes; a walled-out user sees nothing
(404, absent from lists and links), not even a hidden parent's id; restriction to named people and never to
nobody; no self-denial and no walls for staff; firm isolation; and firm
deletion taking every matter table with it.

Front end: `web/src/modules/matters/__tests__/api.spec.ts` (labels, stages
per type, choices, custom value display, field keys).

## Not built yet

- An AML/CTF step at opening: see above.
- Making an existing client primary (today the first client is primary, and
  the next is promoted if it is removed).
- **Deleting a whole firm in one statement can fail once it holds matters.**
  MySQL refuses a cascade that touches too many tables ("Foreign key cascade
  delete/update exceeds max tables limit of 30"), and matters are reached from
  the firm along many paths (types, stages, staff, enquiries, parents). The
  specs delete the firm's matters first, then the firm. There is no firm
  deletion feature yet; when one is built it must do the same, for example
  through a registry where each module removes its own rows first.
- Matter types do not yet count their matters before deletion; deleting a type
  leaves its matters with no type, **and deletes the custom fields set up for
  that type together with every value recorded in them** (the key cascades).
  To fix with the setup module: refuse deleting a type that has matters or
  fields, as a 409.
- When a matter's type changes, the new type's required custom fields are not
  yet enforced until they are next saved.
- Cross-firm specs cover matters, timeline, clients and walls; the remaining
  link and setup endpoints are scoped the same way but have no spec of their
  own yet.
