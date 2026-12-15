# Step 28 — UI UX Architecture

## Concepts and business rules

Desktop-first professional legal UI, global navigation plus matter workspace; shared components and consistent list/detail/form states. Permission-based navigation is not backend authorisation.

## Practical example and follow-up

Matter workspace tabs overview, contacts, documents, tasks, finance, activity; side-by-side AI extraction/source review; financial posting preview, no editable balances.

## Software design and implementation

Vue module routes/pages/components/services; PrimeVue DataTable, AutoComplete, Stepper, Dialog, Timeline, FileUpload. Accessible statuses, firm switch clears state, separate portal shell and explicit publication. Earlier exact UI discussion unavailable.

## Prior project specification (supplement)

# UI/UX
PrimeVue application shell with sidebar, firm switcher, global search, notifications and user menu. Matter workspace tabs: overview, clients/participants, team, tasks/workflow, calendar, documents, communication, finance, compliance, activity and enabled practice tabs. Use DataTable server pagination/filter/sort, accessible labels, keyboard navigation, consistent forms, validation, loading/empty/error states, confirmation for consequential actions. Financial totals read-only. AI verification split view source document and extracted fields, page reference, edit/approve/reject. Portal separate navigation and explicit publications. Hide unavailable actions but enforce backend permissions. Responsive desktop-first with mobile access to essential tasks. No approved visual mockups yet.
