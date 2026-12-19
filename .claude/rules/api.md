---
paths:
  - "app/modules/**/handlers/**"
  - "app/config/Router.cfc"
---

# API endpoints

- Every route lives under `/api/v1`. Modules register their routes through Core's
  route registry, not in `app/config/Router.cfc`.
- Every response is `{"data":…,"meta":…}` or `{"error":{"code":…,"message":…}}`.
  Lists put paging in `meta` (`page`, `perPage`, `total`).
- A refusal about particular fields adds `fieldErrors` (`{ "email": "..." }`).
  Check required fields with `refuseMissing()`; a service names the field it is
  refusing in `throw( ..., extendedInfo = "email" )` and `failFromException()`
  puts it there.
- A record people edit returns `version`. A PATCH may send it back; call
  `refuseIfStale()` before changing anything. A newer version answers 409
  `stale` (the repository's `WHERE version = ?` is the real guarantee).
- A change of legal or financial state is its own command, not a status edit:
  `POST /matters/:id/activate`, `/invoices/:id/issue`, `/trust/receipts`.
  Each checks its own rules and permission.
- A write that must not happen twice (converting an enquiry, issuing an invoice,
  any trust posting) takes an `Idempotency-Key` header and answers a repeat with
  the first result.
- Every action declares a permission in `variables.permissions`. An undeclared
  action is refused (fail closed). API permissions reuse the screen permission
  slugs (`matters.view`), never an `api.` prefix.
- Every write records a before/after snapshot in the change log. A financial
  posting does it inside its own transaction: pass `auditor( prc )` to the service.
- Status codes: 200 read/update, 201 create, 204 delete, 401 no or bad token,
  403 wrong firm or missing permission, 404 not found *in this firm*, 409
  conflict or `stale`, 422 validation. A row owned by another firm is a 404, so its existence is not leaked.
