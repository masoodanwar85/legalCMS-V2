---
paths:
  - "resources/database/**"
  - "app/modules/**/resources/database/**"
---

# Migrations and seeds

- Migrations are raw qb schema builder code. They have no application context:
  no WireBox, no services.
- Never edit a migration that has been merged. Add a new one.
- Tables: InnoDB, `utf8mb4` / `utf8mb4_unicode_ci`, `BIGINT UNSIGNED` ids,
  `created_at` / `updated_at` `DATETIME`.
- Every firm-owned table has `firm_id BIGINT UNSIGNED NOT NULL`, a foreign key to
  `firms.id` with `ON DELETE CASCADE`, and indexes that start with `firm_id`.
- Uniqueness that is per firm (a matter number, a client code) is a composite
  unique index on `(firm_id, column)`, never on the column alone.
- Every migration has a working `down()`.
