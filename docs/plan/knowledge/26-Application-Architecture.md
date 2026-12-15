# Step 26 — Application Architecture

## Concepts and business rules

Final stack CFML/ColdBox HMVC, Vue 3 + PrimeVue, MySQL 8+. TypeScript, Pinia, WireBox, qb, cfmigrations, cbSecurity, TestBox proposed. Earlier Laravel approach superseded.

## Practical example and follow-up

Same-origin Vue frontend and /api/v1 ColdBox backend. Thin handlers → services/actions → repositories; public cross-module contracts, outbox and persistent jobs.

## Software design and implementation

Monorepo backend/frontend/database/docs/deployment; modules_app business modules. Secure HttpOnly sessions/CSRF, server permissions, provider-independent AI gateway. Adobe CF vs Lucee and dependency compatibility unresolved.

## Prior project specification (supplement)

# Application architecture
ColdBox HMVC modular monolith, Vue 3 + TypeScript + PrimeVue, MySQL 8+. Proposed supporting libraries: WireBox, qb, cfmigrations, cbSecurity, cbValidation, LogBox, CacheBox, TestBox, Vite, Pinia, Vue Router, Axios, TanStack Query, Vitest, Playwright. Pin compatible versions after runtime selection (Adobe ColdFusion vs Lucee not yet decided). Backend modules under backend/modules_app/<module> with ModuleConfig.cfc, handlers, models/services, repositories, policies, validators, contracts and tests. Frontend src/modules/<module> with pages, components, services, types, composables and routes. Shared infrastructure for tenancy, audit, numbering, storage, events, approvals and integrations. Thin handlers → validation/policy → service → repository → MySQL. Service owns transaction; after-commit events and durable outbox for external jobs. No cross-module writes. REST /api/v1; server authoritative for financial calculations. Private files via authorized download. One deployable backend, static frontend, separate environments. Python only for specialized AI processing when justified. Apache POI candidate for DOCX generation; verify fidelity. Deployment and backup requirements: TLS, encrypted offsite backups, consistent DB/files, restoration tests, monitoring, recovery objectives agreed before production.
