# Contacts and clients (plan modules A04 and A05)

The `clients` module (`app/modules/clients`) holds every person and
organisation a firm deals with (contacts) and the ones it acts for (clients).
It depends on Core and on Setup, which issues client numbers. Intake (B01) and
the conflict check (B02) will land here next, which is why the module is called
`clients` rather than `contacts`. See [docs/plan/modules/](../plan/modules/).

## Tables

| Table | Holds |
| --- | --- |
| `contacts` | One row per person or organisation: kind, display and sort names, status (`active`, `archived`), notes, version |
| `contact_individuals` | A person's title, name parts, preferred name, dates of birth and death, occupation |
| `contact_organisations` | Legal and trading names, type (company, trust, partnership, association, government, other), ABN, ACN |
| `contact_names` | Former names (written by the service when a name changes) and aliases (entered by staff) |
| `contact_addresses` | Postal, residential, business or other; one may be primary |
| `contact_emails` | Work, personal or other |
| `contact_phones` | Mobile, work, home, fax or other |
| `contact_relationships` | "Contact is *relationship* of related contact": spouse, director, trustee, executor... |
| `clients` | A contact the firm acts for: client number, status (`active`, `former`), opened and closed dates, notes, version |
| `contact_merges` | One duplicate folded into a contact: its name, its client number if that went too, who and when |

Migrations: `2026_12_15_130000_create_contacts_and_clients` and
`2026_12_15_130100_seed_client_permissions`.

## Decisions

**Every client is a contact; not every contact is a client.** A beneficiary,
an opposing party or a real estate agent is a contact only. A contact is a
client at most once per firm (unique `firm_id, contact_id`).

**Two people are two contacts, always.** Joint clients (spouses making mirror
wills) are two contacts and two clients linked by a `spouse` relationship,
never one merged record.

**The kind is fixed.** Individual or organisation is chosen at creation and
cannot be changed. Display and sort names ("Jane Citizen", "Citizen, Jane")
are built by `ContactService` from the detail row, never sent by a client.

**Names are never lost.** When a name changes the old one is kept as a
`previous` name, so a conflict search years later still finds "Jane Smith"
after she becomes "Jane Citizen".

**A client is never deleted.** There is no DELETE route for clients; the
one exception is undoing an [import](imports.md) nobody has touched since. A former
client stays with status `former` and a closed date (today, if none is given),
because a conflict check must still find them. A contact who is or was a
client cannot be deleted either (409); archive it instead.

**A client number is given once.** It comes from the firm's `client` sequence
in Setup unless one is supplied (up to 40 letters, digits, `/ - .`), is unique
within the firm, and cannot be changed afterwards (422). The number is taken
inside the insert's transaction, so a failed insert gives it back rather than
leaving a gap.

**Lists go with the contact.** Addresses, emails, phones and aliases are sent
with the contact and replace its lists when present (at most 20 rows each).
The contact row is rewritten on every change, so its `version` catches a stale
edit of any of them.

**ABN and ACN are checked.** Stored as digits only and validated by their
checksums (`ContactService.isValidAbn`, `isValidAcn`). Not unique: a firm may
hold two records for one company until someone merges them.

**Cross-firm links are refused twice.** Child rows use composite keys
`(contact_id, firm_id) REFERENCES contacts (id, firm_id)`, so the database
refuses a link between firms; the service checks first so the API answers 422
naming the field. Another firm's contact reads as "no such contact". Keys
CASCADE from `firms` rather than RESTRICT, for the reason in
[staff.md](staff.md). "Not related to itself" is a service check, because
MySQL refuses a CHECK on a column a cascading foreign key uses.

**Search.** `q` matches the display name, a former name or alias, an email,
or (with 4+ digits) a phone number by its digits however it was typed. An
unknown `kind` or `status` filter returns nothing rather than everything.

**Merging (A04.8).** `ContactMergeService` keeps one contact, moves what points
at the other and deletes it, in one transaction with its change log entries.

- Core rules live here, but what points at a contact lives in many modules. Each
  registers its columns with `ContactMergeRegistry` from `onLoad`, saying which
  are part of a unique key (`onceIn`) and which rows may never change
  (`fixedWhen`: issued bills, payments, trust ledgers).
- **A new foreign key to `contacts` or `clients` must be registered.** A spec
  compares the registry with the database's own keys, and at run time a merge
  rolls back if anything still points at the record it is about to delete,
  because a CASCADE or SET NULL would lose it silently.
- When only the contact going is a client, its client record moves whole, so
  bills and trust money do not change. When both are, the one going must have no
  fixed records.
- Bills, payments and trust ledgers are locked before they are checked, so a draft
  being issued at that moment cannot slip through.
- The ids of every row moved go in the change log as `contact_merge`, which
  anyone walled off from a matter cannot read.
- `contact_merges` keeps the old name and client number: `GET /clients?q=` finds
  the kept client by it, and it is never given out again.
- Refusals never name a matter, because the person merging may be walled off
  from it.

## Endpoints

All under `/api/v1`, routed through Core's `ApiRouteRegistry` in the module's
`onLoad`. Every write is audited with before and after snapshots.

| Endpoint | Permission |
| --- | --- |
| `GET /contacts` (paged; `q`, `kind`, `status`), `GET /contacts/:id` | `contacts.view` |
| `POST /contacts`, `PATCH /contacts/:id` | `contacts.manage` |
| `DELETE /contacts/:id` (never a client) | `contacts.delete` |
| `GET /contact-duplicates`, `GET /contact-merges?keepId=&goneId=` (what it would do), `POST /contact-merges` | `contacts.merge` |
| `GET /contact-relationships?contactId=`, `GET /:id` | `contacts.view` |
| `POST /contact-relationships`, `DELETE /:id` | `contacts.manage` |
| `GET /clients` (paged; `q`, `status`), `GET /clients/:id` | `clients.view` |
| `POST /clients`, `PATCH /clients/:id` | `clients.manage` |

## Permissions

| Slug | Owner | Staff |
| --- | --- | --- |
| `contacts.view` | yes | yes |
| `contacts.manage` | yes | yes |
| `contacts.delete` | yes | no |
| `contacts.merge` | yes | no |
| `clients.view` | yes | yes |
| `clients.manage` | yes | yes |

New firms get these from `RoleService.seedDefaultRolesForFirm()` (the owner
takes the whole catalogue; the module's `onLoad` extends the staff role).
Firms that existed before are granted them by the seed migration.

## Tests

`tests/specs/integration/clients/ClientsApiSpec.cfc` (20 specs): creation and
validation of both kinds, ABN/ACN rules, joint clients, relationship rules,
former names and search, firm isolation, stale edits, staff permissions,
client numbering, former clients, listing, and firm deletion.

`ContactMergeApiSpec.cfc` (25 specs): what moves, names kept, money and legal
holds refused, stale edits, firm isolation and likely duplicates.

## Screens

In `web/src/modules/clients/`:

- **Contacts** (`/contacts`): a paged list with search, kind and status filters.
- **A contact** (`/contacts/new`, `/contacts/:id`): plain text, with Edit
  opening one form for a person or an organisation: names, addresses, emails,
  phones, aliases, notes and status. Beside it, the client record ("Make client",
  with an optional number, or "Mark former client"), the relationships, with a
  search to add one, and identity checks.
- **Possible duplicates** (`/contacts/duplicates`) and **Merge two contacts**
  (`/contacts/merge?keep=&gone=`): side by side, with the result.
- **Clients** (`/clients`): a paged list by name or number. A row opens the
  contact.

## Not built yet

- Identity checks, authorities to instruct, intake and the conflict check
  were built in group 7: see [intake.md](intake.md).
