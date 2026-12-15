# Step 24 — Module Dependencies

## Concepts and business rules

Distinguish mandatory, optional, read-only, event and external dependencies. Avoid circular coupling through orchestration. Draft matter may precede completed onboarding; trust independent of billing; AI optional.

## Practical example and follow-up

MatterOnboardingService coordinates contacts, conflict, engagement and activation. Outbox event saved with business transaction; external jobs retry idempotently.

## Software design and implementation

modules, module_dependencies, firm_modules, entitlements, domain_events, deliveries. Version-controlled manifests; disabling module preserves records. Unit, contract, integration and E2E tests.

## Prior project specification (supplement)

# Dependencies
Mandatory baseline: tenancy, authorization, audit and configuration for every applicable module. A04→A05; A02/A05/A06→B04; A04→B01/B02; A05→B03; B04/B06→B05; B08→B09; B04→B11/B12; B04/A02/A05→C01→C02/C04; B04/A04→C03; A01/A03/D03→C05/C06; B04/A04→E01–E09; B08→E02/E04/E06; B11→E06; F03→F05; A03/A05→F01; A01/A03/A08/D03→G01→G02–G06. B08 also required for G02; B10 for G06. D04 supports closure. Arrows mean prerequisite to dependent. Draft matter can exist before onboarding clearance. Optional integrations must not create circular dependencies. Wills, probate and estate administration share estate/contact records where appropriate but do not require prior matters. Trust is independent of billing; transfer orchestrator coordinates confirmed events. Use synchronous services for mandatory checks, after-commit events for side effects and outbox for reliable external delivery.
