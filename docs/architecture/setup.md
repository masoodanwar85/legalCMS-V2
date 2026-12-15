# Setup data (plan module A06)

The `setup` module (`app/modules/setup`) holds how a firm classifies its work
and numbers it. It is the first feature module outside Core, and it depends on
Core only. Matters will classify and number themselves from here, and nothing
here knows about matters.

## Tables

| Table | Owner | What it holds |
| --- | --- | --- |
| `jurisdictions` | Shared | The Commonwealth, the six states and two territories. Seeded by the migration and read-only through the API. |
| `practice_areas` | Firm | Broad fields of work, such as Wills and Estates or Property. The name and code are unique in the firm. |
| `matter_types` | Firm | A specific service inside one practice area, such as Probate application. The name is unique within its area and the code is unique in the firm. |
| `matter_subtypes` | Firm | An optional refinement of a matter type. |
| `number_sequences` | Firm | One counter per firm and key (`matter`, `client`), with a prefix and a number of digits. |

Types point to their area, and subtypes to their type, through composite keys
of the form `(x_id, firm_id) REFERENCES x (id, firm_id)`. That means the
database itself refuses a link between two firms. The keys use CASCADE, for
the reason given in `.claude/rules/migrations.md`. So the rule "cannot delete
an area that still has types" is enforced by `SetupService`, which answers 409.
To retire something that is in use, make it inactive. An inactive area or type
cannot be given new children, but the children it already has keep it.

## Numbering

`SetupService.nextNumber( firmId, "matter" )` returns the next number, such as
`M00042`. It locks the sequence row (`SELECT ... FOR UPDATE`) and increments it
in the same transaction. If the caller already has a transaction open, the
call joins it. A matter that fails to save then rolls the counter back too.

The spec runs 8 threads that take 5 numbers each. It checks that all 40
numbers are different, including on a firm's first allocation, when the
threads also race to create the row.

Admins can change the prefix, the number of digits and the next value. The
next value can only go up, because a lower one may already have been issued.
Every allocation also bumps the row's `version`. So if a number is issued while
an admin is editing the row, their save is refused as stale and they have to
reload, instead of silently overwriting the counter.

Rows are created on first use, with prefix `M` or `C` and 5 digits. Numbers are
never issued over HTTP. The module that owns the record being numbered calls
the service.

## API and permissions

| Endpoint | Permission |
| --- | --- |
| `GET /api/v1/jurisdictions` | `setup.view` |
| `GET /api/v1/practice-areas`, `/:id` | `setup.view` |
| `GET /api/v1/matter-types[?practiceAreaId=]`, `/:id` | `setup.view` |
| `GET /api/v1/matter-subtypes[?matterTypeId=]`, `/:id` | `setup.view` |
| `POST`, `PATCH`, `DELETE` on those three | `setup.manage` |
| `GET /api/v1/number-sequences`, `/:id` | `setup.view` |
| `PATCH /api/v1/number-sequences/:id` | `setup.manage` |

The owner role holds both permissions. The module's `onLoad` adds `setup.view`
to the staff role through `RoleService.extendDefaultRole()`, so Core never
lists a feature module's permissions. The migration grants the same
permissions to firms that already exist.

## Screens

- **Matter types** (`/setup/matter-types`) shows three linked lists. Choose an
  area to see its types, then choose a type to see its subtypes.
- **Numbering** (`/setup/numbering`) shows each sequence and its next number,
  with an edit dialog that previews the result.

## Not built yet

- **Versioned jurisdiction settings.** The plan says jurisdiction settings
  should be versioned. Nothing is configured per jurisdiction yet. This waits
  for the first rule that differs by state, and no such rule will be written
  until a qualified adviser has checked it (see AGENTS.md).
- **`matter_type_jurisdictions`** (which states a matter type applies in) and
  **`matter_type_roles`** (the parties a matter type needs) come with matters.
- **`courts` and `court_locations`** come with the calendar and court group (B11).
- **Year or office tokens in numbers**, such as `2026/00042`. Not built until a
  firm asks for them.
- **Starter practice areas for a new firm.** A firm starts with empty lists.
