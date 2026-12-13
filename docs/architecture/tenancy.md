# Tenancy: firms (Group 2)

How LegalCMS serves many law firms from one application and one database, and
how a request is attributed to exactly one firm. Ported from myCFCMS's
multi-tenancy (`sites` there, `firms` here); the decisions and their reasons
carry over unchanged.

---

## 1. The model

One application, one MySQL database, many firms. A **firm** is a row in
`firms`; every firm-owned table carries `firm_id`. See
[overview.md](overview.md#2-multi-tenancy-shared-schema-firm_id) for why a shared
schema rather than a database per firm.

## 2. Tables

Migration: `resources/database/migrations/2026_12_13_120000_create_tenancy_tables.cfc`.
Explicit MySQL DDL, InnoDB, `utf8mb4_unicode_ci`. Needs MySQL 8.0.16+.

| Table | Holds | Key constraints |
| --- | --- | --- |
| `firms` | `name`, `slug`, `status` (`active`/`inactive`), `timezone`, `locale` | `slug` unique; `status` CHECK |
| `firm_domains` | Hostnames that route to a firm, `is_primary`, `is_active` | `domain` **globally unique**; at most one primary per firm (functional unique index); FK to `firms` with cascade |
| `firm_settings` | Key/value settings per firm | Unique `(firm_id, setting_key)`; FK with cascade |

The unique index on `firm_domains.domain` is what makes "a hostname belongs to
one firm" a database guarantee rather than a convention. Deleting a firm removes
its domains and settings with it, which is also what makes test teardown
(`DELETE FROM firms WHERE slug LIKE 'zzt-…%'`) reliable.

Deliberately not added yet: contact details, billing defaults, branding and plan.
They belong in `firm_settings` or in the module that needs them.

## 3. Resolving the firm for a request

```
Request
  -> TenantInterceptor.preProcess        clears any previous firm first
  -> TenantResolver.resolveFromEvent     Host header, then CGI
  -> DomainNormalizer.normalize          lower-case; strip scheme, port, path, trailing dot
  -> FirmRepository.findActiveByDomain   active domain AND active firm
  -> TenantContext.setCurrentTenant      also prc.currentFirm
```

- `TenantContext` is the only answer to "which firm is this request for?".
  `getCurrentTenantId()` is what repositories scope by. It keeps its state in the
  `request` scope, so it is safe to inject into singletons.
- An unknown host is not an error here: the context stays empty and
  `onTenantNotResolved` is announced. The health check needs no firm. Refusing
  firm-scoped API calls on an unknown host is the API boundary's job (Group 3).
- `127.0.0.1`, `localhost` and `::1` are in the core module's `ignoredDomains`,
  so requests on them never touch the database.

## 4. Local development

Browsers resolve every `*.localhost` name to `127.0.0.1`, so each firm gets its
own host with no hosts-file edits:

```bash
box migrate up
cp resources/database/seeds/DemoFirms.cfm public/__demofirms.cfm
curl http://127.0.0.1:8600/__demofirms.cfm      # creates demo and second
rm public/__demofirms.cfm

curl http://demo.localhost:8600/api/v1/health     # "firm": {"slug": "demo", ...}
curl http://second.localhost:8600/api/v1/health   # "firm": {"slug": "second", ...}
```

In production a firm's primary domain will be `<slug>.<APP_BASE_DOMAIN>`, plus
any custom domain the firm brings.

## 5. Isolation tests

| Spec | Proves |
| --- | --- |
| `tests/specs/integration/tenancy/TenantInterceptorSpec.cfc` | The right firm is resolved among several; a previous request's firm never leaks; a deactivated firm stops resolving |
| `tests/specs/integration/tenancy/TenancyPersistenceSpec.cfc` | A domain cannot belong to two firms (in the service and in MySQL); settings stay per firm; cascades work |
| `tests/specs/integration/HealthSpec.cfc` | Over HTTP routing, firm A's host reports firm A and never firm B |
| `tests/specs/unit/tenancy/*` | Normaliser, resolver, context and service rules without a database |
