---
paths:
  - "resources/database/**"
  - "app/modules/**/resources/database/**"
---

# Migrations and seeds

- Migrations write explicit MySQL DDL through `queryExecute`, as myCFCMS does,
  because qb's schema builder does not emit the engine, charset, collation,
  CHECK constraints or functional indexes we rely on. Requires MySQL 8.0.16+.
- Migrations have no application context: no WireBox, no services.
- Never edit a migration that has been merged. Add a new one.
- Tables: InnoDB, `utf8mb4` / `utf8mb4_unicode_ci`, `BIGINT UNSIGNED` ids,
  `created_at` / `updated_at` `DATETIME`.
- Every firm-owned table has `firm_id BIGINT UNSIGNED NOT NULL`, a foreign key to
  `firms.id` with `ON DELETE CASCADE`, and indexes that start with `firm_id`.
- Uniqueness that is per firm (a matter number, a client code) is a composite
  unique index on `(firm_id, column)`, never on the column alone.
- A table that points at another firm-owned table carries `firm_id` too, and
  the foreign key is composite: `(other_id, firm_id) REFERENCES other (id,
  firm_id)`, with `UNIQUE (id, firm_id)` on the target. The database then
  refuses a matter in firm A that points at a client in firm B. See
  `user_roles` and `staff_offices` for the pattern. An optional reference
  (`job_title_id`) cannot be composite, because `SET NULL` would null
  `firm_id` too: make it a single-column `ON DELETE SET NULL` key and check
  the firm in the service.
- **Never `ON DELETE RESTRICT` between firm-owned tables.** Tested on MySQL
  8.0: a RESTRICT key between two tables that both cascade from `firms` makes
  `DELETE FROM firms` fail, which breaks the platform purge and every spec's
  teardown. Use CASCADE on the composite key, and enforce "cannot delete while
  in use" in the service (409 `...InUse`). Legal and financial records (a
  contact on a matter, a posted invoice, a trust entry) get no delete action
  at all: they are closed, archived or reversed.
- **No CHECK on a column a cascading foreign key uses.** MySQL 8 refuses it
  (error 3823): `CHECK (contact_id <> related_contact_id)` cannot sit beside
  `FOREIGN KEY (contact_id, ...) ... ON DELETE CASCADE`. Enforce it in the
  service.
- A table people edit through a form has `version INT UNSIGNED NOT NULL
  DEFAULT 1`, and its repository updates through `BaseRepository
  .updateVersioned()`, so a stale save is refused rather than overwriting.
- Money and rates are `DECIMAL(19,4)` with explicit rounding, never `FLOAT`.
  Balances are derived from postings, not stored as an editable column.
- Timestamps are UTC `DATETIME`. A legal or court deadline is a local `DATE`
  plus the timezone it is in, because "due 5 March in Sydney" is a date, not an
  instant.
- Every migration has a working `down()`.
