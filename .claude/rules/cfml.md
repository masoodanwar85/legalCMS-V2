---
paths:
  - "app/**/*.cfc"
  - "app/**/*.cfm"
  - "tests/**/*.cfc"
---

# CFML code

- Adobe ColdFusion 2025 is the target engine. Check every trap in AGENTS.md before
  you finish: elvis on falsy values, `isNull()` on missing keys, mixed positional
  and named arguments, arrays passed by value, BIF names shadowing methods.
- Handlers read the request, call one service, and respond. No queries, no
  business rules, no `cfhttp` in a handler.
- Services know nothing about HTTP: no `event`, `rc`, `prc`, `cgi` or `session`.
- Data access is qb inside a `*Repository.cfc`. No `queryExecute` with string
  concatenation, ever; bind every value.
- Every repository method on a firm-owned table scopes by
  `tenantContext.getCurrentTenantId()`. A firm id never comes from arguments the
  client controls.
- After changing a singleton or a `ModuleConfig.cfc`, reinitialise with
  `/healthcheck?fwreinit=1` before you trust a test run.
- Comments explain *why*, never *what*.
