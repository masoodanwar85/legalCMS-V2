---
paths:
  - "tests/**"
  - "web/src/**/__tests__/**"
---

# Tests

- CFML specs run over HTTP: `/tests/runner.cfm?reporter=text&bundles=…`.
- Integration fixtures use the `zzt-` slug prefix and are removed with
  `DELETE FROM firms WHERE slug LIKE 'zzt-…%'` in `afterAll`.
- Every endpoint gets a cross-firm spec: create rows in firm A, call as a user of
  firm B, and assert a 404 or 403 and that nothing changed.
- Assert what must not happen as well as what must.
- If a fixture is unrealistic, fix the fixture, not the assertion.
