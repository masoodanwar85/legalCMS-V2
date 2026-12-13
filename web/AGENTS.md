# AGENTS.md (web)

Rules for the Vue front end. The repository-wide rules in
[../AGENTS.md](../AGENTS.md) apply too.

## Stack

Vue 3 (`<script setup lang="ts">`), Vite, TypeScript, PrimeVue with the Aura
theme, Pinia, Vue Router, Vitest. Node 22.

**PrimeVue is pinned to 4.x** (`primevue` 4.5.5, `@primeuix/themes` 1.2.5), both
MIT. PrimeVue 5 moved to a commercial PrimeUI licence that needs a key and shows
an "Invalid PrimeUI License" badge without one. Do not upgrade to 5 unless the
project has decided to hold a licence.

## Commands

```bash
npm run dev        # Vite on :5173, proxies /api to ColdBox on :8600
npm run build      # vue-tsc type-check + production build
npx vitest run     # unit tests
npm run lint       # oxlint + eslint
```

All three of build, tests and lint must pass before a change is finished.

## Rules

- **Every API call goes through `src/api/client.ts`.** It unwraps the
  `{data, meta}` envelope and throws `ApiError` for `{error}`. Never call
  `fetch` from a component.
- **Never send a firm id.** The API works out the firm from the host and the
  token. A firm id in a request body is a bug.
- **PrimeVue first.** Use its `DataTable`, `Dialog`, `DatePicker`, `FileUpload`,
  `Toast` and form components before writing your own. Style with its design
  tokens (`var(--p-…)`), not hard-coded colours.
- **Feature code lives in `src/modules/<name>/`**: `api.ts` for typed calls,
  `views/`, `components/`, and a `routes.ts` the router imports. Shared pieces
  go in `src/components/`.
- **Permissions in the UI are for display only.** Hiding a button is a courtesy;
  the API is what refuses.
- **Types for every API shape.** No `any` on data that came from the API.
- Tests live in `__tests__/` beside the code. Test behaviour through the public
  surface (a component's rendered output, a function's return), not internals.
