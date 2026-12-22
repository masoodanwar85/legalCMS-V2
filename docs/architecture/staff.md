# Firm structure and staff

Plan modules A01 (firm management) and A02 (staff management); see
[docs/plan/modules/](../plan/modules/). Held in Core, beside firms and users,
because every later module (matters, time, billing) points at staff.

## Tables

| Table | Holds |
| --- | --- |
| `firm_offices` | Where the firm practises from: name, short code, address, contact details |
| `departments` | Practice groups: Wills and Estates, Litigation |
| `job_titles` | Principal, Senior Associate, Paralegal |
| `staff` | The people work is recorded against, with or without a login |
| `staff_offices` | Which offices a person works from; at most one primary |
| `staff_departments` | Which departments a person belongs to |
| `practising_certificates` | One row per certificate period, kept as history |

## Decisions

**Staff are not users.** A user signs in; a staff member is someone the firm
records work against. A paralegal may have no login, and a person who leaves
keeps their staff record (inactive, with an end date) because matters and time
will point at them. `staff.user_id` links the two; one staff record per login.

**A job title is not a role.** The title is what someone is called; the role
is what they may do in the system. They are kept apart on purpose.

**Cross-firm links are refused twice.** The assignment and certificate tables
carry `firm_id` with composite foreign keys, so the database refuses an office
from another firm. The service checks first, so the API answers a 422 naming
the field instead of a database error. `user_id` and `job_title_id` are
optional single-column keys (a composite key cannot set NULL when `firm_id` is
NOT NULL), so the service is the check for those.

**No RESTRICT keys between firm-owned tables.** Tested on MySQL 8.0: a RESTRICT
key between two tables that both cascade from `firms` makes deleting the firm
fail. "Cannot delete an office that people work from" is enforced by
FirmStructureService (409), and the usual answer is to make it inactive.

**Inactive is not deleted.** An inactive office, department or job title stays
on the people who already have it, and cannot be newly given to anyone.

**Practising certificates are history.** A renewal is a new row, there is no
delete, and the person a certificate belongs to cannot be changed.
`jurisdiction`, `category` and `conditions` are free text: the categories are
the regulator's, and this system does not encode them.

## Endpoints

| Endpoint | Permission |
| --- | --- |
| `GET /offices`, `/departments`, `/job-titles` (and `/:id`) | `firm.view` |
| `POST`, `PATCH`, `DELETE` on those | `firm.structure.manage` |
| `GET /staff` (paged), `GET /staff/:id` (with certificates) | `staff.view` |
| `POST /staff` | `staff.create` |
| `PATCH /staff/:id` | `staff.update` |
| `GET /practising-certificates?staffId=`, `GET /:id` | `staff.view` |
| `POST`, `PATCH /practising-certificates` | `staff.update` |

Every update takes an optional `version` and answers 409 `stale` if the record
moved on. The owner role holds all of these; the default staff role gets
`staff.view`.

## Reminders

`CertificateReminders@core` is a `ReminderRegistry` source (see
[access-and-api.md](access-and-api.md#reminder-emails-a07)): 60, 30 and 7 days
before `valid_to`, and once it has passed, unless a later certificate for the
same jurisdiction exists. To the holder and everyone with `staff.update`.

## Screens

**Staff** (`/admin/staff`) and **Offices & teams** (`/admin/structure`) in the
Vue app.

## Postponed

- Effective-dated office and department assignments. Changes are in the change
  log for now.
- Billing rates per person (`staff_billing_rates`, plan C01): with billing.
- Matter team members (B04): with matters. The plan's acceptance test,
  "inactive staff cannot receive new assignments", applies there.
