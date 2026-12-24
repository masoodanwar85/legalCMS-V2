# Calendar, deadlines and court proceedings (plan modules B07 and B11)

Group 10. The `calendar` module, which depends on `core`, `setup`, `clients`
and `matters`.

It holds three things that a litigation diary needs together:

- **Calendar events**: appointments and meetings, for a matter or for the
  firm as a whole.
- **Legal deadlines**: court, statutory, limitation and contractual dates on
  a matter, each with the source of its date, a second person's verification
  and the history of every date it has had.
- **Court proceedings**: a court case kept apart from the matter (one matter
  may have several, and one proceeding may serve several matters), with its
  parties, listings, orders and what they oblige, documents filed and
  documents served.

**Nothing here calculates a legal deadline.** A person enters the date and
where it comes from (an order, a rule, an Act, a contract, a letter), and a
second person checks it against that source. The system never counts days
from a rule.

    deadline: open ─verify (someone else)─> open, verified
                │        ▲
                │        └── any change of date or source clears the check
                ├─complete─> met     ─reopen (reason)─> open
                └─vacate (reason)─> vacated ─reopen (reason)─> open

    hearing: listed ─adjourn (reason)─> adjourned ──> new listing (listed), linked back
                   ├─vacate (reason)─> vacated
                   └─heard (outcome)

    obligation: recorded (page ref) ─verify (someone else)─> verified ─schedule─> deadline

## Legal dates

A deadline, a listing, an obligation or an event is a **local date**, an
optional **24-hour time** and the **IANA time zone** it was set in, because
that is how a court or a contract states it. They are stored as a `DATE`, a
`CHAR(5)` `HH:MM` time (empty means any time that day) and a zone name, and
are **never converted**. A 4pm Perth deadline shows as 4pm Perth on a Sydney
screen, with its zone named.

- Zones allowed: Australia/Sydney (the default), Melbourne, Brisbane,
  Adelaide, Darwin, Perth, Hobart, Lord_Howe, Eucla and Broken_Hill.
- `CHAR(5)` and not `TIME`, because `FirmRecordRepository` has no time type
  and a time with no date or zone means nothing on its own.
- "Today" (for overdue and reminders) is today in Sydney, whatever zone the
  server runs in.

## Tables

Migration `2026_12_19_100000_create_calendar_tables`. Every table has
`firm_id`. Links between the firm's own rows use composite `(x_id, firm_id)`
keys with `ON DELETE CASCADE`, so no row can point into another firm. Optional
links (staff, a jurisdiction, a contact, a hearing, a filing) are
single-column `SET NULL` keys, each checked by the service to be the same
firm (and, for a hearing or filing, the same proceeding).

| Table | What it holds |
| --- | --- |
| `calendar_events` | Kind (appointment, meeting, conference, other), title, notes, location, start and end (date, time, zone), an optional matter and an optional staff member. Versioned. |
| `deadlines` | The matter, an optional proceeding, kind (court, statutory, limitation, contractual, other), title, due date, time and zone, the **original** due date, source type and **source reference** (required), days to remind before, the responsible staff member, status (open, met, vacated), who set the date, who verified it and when, who closed it and why. Versioned. |
| `deadline_revisions` | Every date a deadline has had: previous and new date and time, previous and new zone, previous and new source, the reason (required), who and when. Never edited. |
| `proceedings` | Title, court name, registry, division, file number (unique per firm and court), jurisdiction, status (active, stayed, concluded, discontinued), commenced and concluded dates, notes. Versioned. |
| `matter_proceedings` | Which matters a proceeding belongs to, with a note. |
| `proceeding_participants` | The parties: a contact, their role (plaintiff, defendant, applicant, respondent, appellant, cross-claimant, cross-defendant, third party, intervener, interested party, other), who represents them (a contact), whether they are the firm's client. |
| `hearings` | Listings: kind (directions, mention, callover, interlocutory, conference, mediation, pre-trial, final hearing, judgment, appeal, other), date, time, zone, location, judicial officer, appearing staff member, status (listed, adjourned, vacated, heard), the listing it was adjourned from, the reason, the outcome. Versioned. |
| `court_orders` | Orders made: date, judicial officer, kind (interlocutory, consent, final, other), summary, text, source reference, the listing they were made at. Versioned. |
| `court_order_obligations` | What an order requires: description, **page reference** (required), who must do it (us, other side, all parties, court, other), due date, time and zone, who recorded it, who verified it, the deadline made from it. Versioned. (The plan's `court_order_items`.) |
| `document_filings` | Documents lodged with the court: title, filed by (us, other side, other), method (online, registry, post, other), status (prepared, lodged, accepted, rejected), lodged and accepted dates, court reference, notes. Versioned. |
| `document_services` | Documents served on a party: title, the filing it came from, served on (a contact, or a name), method (personal, post, email, online, solicitor, substituted, other), date and time, served by, proof of service, notes. Versioned. |

Migration `2026_12_19_100100_seed_calendar_permissions` adds the five
permissions below.

## Decisions

**Deadlines**

- **A source is required.** Every deadline says where its date comes from,
  in words a second person can check ("Order 3 of 12 May 2026, page 2").
- **Four eyes.** `deadlines.verify` is needed to verify, and the verifier
  must not be the person who last set the date. When it is not recorded who
  set it, nobody can verify until it is set again (fail closed).
- **The verifier names the version they checked.** `verify` requires
  `version`; a date or source changed since then answers 409.
- **The date never changes in place.** A `PATCH` that sends a different date,
  time or zone is refused; the same value in another spelling ("9:30") is
  accepted. `reschedule` takes the new date and a **reason**, keeps whatever
  is not sent (the 4pm stays 4pm, Perth stays Perth), writes a revision with
  the previous date, zone and source, clears the verification, and notes it
  on the matter's timeline.
- **A new source is a change too.** Changing the source type or reference
  writes a revision (with an optional reason, "Source changed" otherwise) and
  clears the verification.
- **Never deleted.** A deadline is met, or vacated with a reason (kept in
  `closed_reason`). Reopening needs a reason too.
- **A closed matter takes no new deadline**, from the form or from an order, no
  reopened one, and no new or linked proceeding.
- **A legal hold keeps the record.** While a matter is held, its orders,
  obligations, filings, service records, parties and events cannot be removed. See
  [engagement-and-closure.md](engagement-and-closure.md#legal-holds).
- **Reminders are computed, not sent.** `dueState` (overdue, today,
  reminder, upcoming, finished) and the `due=reminders` list come from
  `remind_days_before`. There is no email or SMS yet.

**Proceedings and hearings**

- **A proceeding is visible only to someone who can see every one of its
  matters.** This fails closed: linking an open matter to a proceeding of a
  walled matter does not open the proceeding to people kept out of the
  walled one. A hidden proceeding answers 404 everywhere, its listings drop
  out of the calendar, and a deadline that names it shows no proceeding
  title to someone who cannot see it.
- **A proceeding keeps at least one matter**, and a matter with deadlines in
  the proceeding cannot be unlinked (409). The check locks the links, so two
  unlinks cannot both pass.
- **An adjournment keeps the listing history.** The listing is marked
  adjourned with its reason and a new listing is added, linked back to it. A
  listed date is never edited in place. **An adjournment moves no deadline**:
  each deadline changes only through its own reschedule, with its own source.
  The person appearing is carried over only if they may still work on it.
- An adjourned or vacated listing is history: only its outcome can change.
- **Obligations are verified before they become deadlines.** An obligation
  needs a page reference, is verified by someone other than its recorder,
  and only then is scheduled as a deadline (on the chosen matter when the
  proceeding has several). The deadline carries the obligation's
  verification. Once scheduled, the obligation is frozen.
- **What an order says is frozen once a deadline comes from it.** Changing
  its date, text, reference or listing is refused (409) after that; before
  that it clears its obligations' verification. An order with a deadline
  cannot be deleted (409).
- **Filing and service are separate**: lodging with the court is one record,
  giving a copy to a party another. A service may point at the filing it
  came from (same proceeding only). Typing a name replaces a chosen contact.
- Court names are free text for now (see "Not built yet").

**Permissions between the two halves**

- A proceeding's deadlines are included only for a user with
  `calendar.view`; a deadline's proceeding title only for one with
  `proceedings.view`. Hearings appear in the calendar only with
  `proceedings.view`.

**Calendar**

- `GET /calendar` merges events, deadlines (not vacated; an open, unverified
  one shows as "unverified") and listings between two days, in date then
  time order. At most 92 days at a time; four weeks from today by default.
- An event with no matter is the firm's own and visible to everyone with
  `calendar.view`; one on a matter follows that matter's walls. Its staff
  member must be active and able to see the matter, checked again when the
  event moves to another matter.

**Audit**

- Every write is recorded in the change log. An adjournment records two
  entries (the old listing updated, the new one created); scheduling an
  obligation records the obligation's update and the deadline's creation.

## Endpoints

| Method and path | Permission | Notes |
| --- | --- | --- |
| `GET /api/v1/calendar?from=&to=&matterId=&mine=&unassigned=&kinds=` | `calendar.view` | `kinds`: event, deadline, hearing (comma-separated). `unassigned`: only open deadlines and listed hearings with nobody active on them, on matters the user is responsible for; a firm owner also gets those of matters with no responsible lawyer who can sign in |
| `GET/POST/PATCH/DELETE /api/v1/calendar-events[/:id]` | `calendar.view` / `calendar.manage` | `{ title, startsOn, kind?, matterId?, staffId?, description?, location?, startsTime?, endsOn?, endsTime?, timezone? }` |
| `GET /api/v1/deadlines?matterId=&proceedingId=&status=&due=&unverified=&mine=&unassigned=&from=&to=&page=` | `calendar.view` | `status`: open (default), met, vacated, all. `due`: overdue, week, month, reminders |
| `GET /api/v1/deadlines/:id` | `calendar.view` | With revisions, the matter's number and title, `verified`, `dueState`, `responsibleName` |
| `POST /api/v1/deadlines`, `PATCH .../:id` | `calendar.manage` | `{ matterId, title, kind, dueOn, sourceType, sourceReference, dueTime?, timezone?, description?, proceedingId?, remindDaysBefore?, responsibleStaffId? }`; a PATCH may carry `reason` for a source change |
| `POST /api/v1/deadlines/:id/reschedule` | `calendar.manage` | `{ dueOn, reason, dueTime?, timezone?, sourceReference?, version? }` |
| `POST /api/v1/deadlines/:id/verify` | `deadlines.verify` | `{ version }` (required) |
| `POST /api/v1/deadlines/:id/complete` | `calendar.manage` | `{ version? }` |
| `POST /api/v1/deadlines/:id/vacate`, `.../reopen` | `calendar.manage` | `{ reason, version? }` |
| `GET /api/v1/proceedings?matterId=` | `proceedings.view` | Each with its next listing |
| `GET /api/v1/proceedings/:id` | `proceedings.view` | Matters, parties, listings, orders with obligations, filings, service, and deadlines (with `calendar.view`) |
| `POST /api/v1/proceedings`, `PATCH .../:id` | `proceedings.manage` | `{ matterId, title, courtName, registry?, division?, fileNumber?, jurisdictionId?, status?, commencedOn?, concludedOn?, notes? }` |
| `POST /api/v1/matter-proceedings`, `DELETE .../:id` | `proceedings.manage` | `{ proceedingId, matterId, note? }` |
| `POST /api/v1/proceeding-participants`, `DELETE .../:id` | `proceedings.manage` | `{ proceedingId, contactId, role, representedById?, isOurClient? }` |
| `GET /api/v1/hearings/:id`, `POST`, `PATCH .../:id` | `proceedings.view` / `proceedings.manage` | `{ proceedingId, listedOn, kind?, listedTime?, timezone?, location?, judicialOfficer?, appearingStaffId? }`; PATCH may set `status` (listed, heard) and `outcome` |
| `POST /api/v1/hearings/:id/adjourn` | `proceedings.manage` | `{ listedOn, reason, listedTime?, timezone?, kind?, location?, judicialOfficer?, version? }`; answers with the new listing |
| `POST /api/v1/hearings/:id/vacate` | `proceedings.manage` | `{ reason, version? }` |
| `GET/POST/PATCH/DELETE /api/v1/court-orders[/:id]` | `proceedings.view` / `proceedings.manage` | `{ proceedingId, madeOn, summary, hearingId?, kind?, judicialOfficer?, orderText?, sourceReference? }` |
| `POST/PATCH/DELETE /api/v1/court-order-obligations[/:id]` | `proceedings.manage` | `{ courtOrderId, description, pageReference, obligedParty?, dueOn?, dueTime?, timezone? }` |
| `POST /api/v1/court-order-obligations/:id/verify` | `deadlines.verify` | `{ version }` (required) |
| `POST /api/v1/court-order-obligations/:id/schedule` | `calendar.manage` | `{ version, matterId? }` (`matterId` when the proceeding has several) |
| `POST/PATCH/DELETE /api/v1/document-filings[/:id]` | `proceedings.manage` | `{ proceedingId, documentTitle, filedBy?, filingMethod?, status?, lodgedOn?, acceptedOn?, courtReference?, notes? }` |
| `POST/PATCH/DELETE /api/v1/document-services[/:id]` | `proceedings.manage` | `{ proceedingId, documentTitle, serviceMethod, servedOn, servedOnId or servedOnName, filingId?, servedTime?, servedBy?, proofOfService?, notes? }` |

`filingMethod` and `serviceMethod` are named so because a field called
`method` collides with ColdBox's request method.

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `calendar.view`, `calendar.manage` | yes | yes |
| `proceedings.view`, `proceedings.manage` | yes | yes |
| `deadlines.verify` | yes | no |

The owner can grant `deadlines.verify` to other roles (for example senior
solicitors), so that a second qualified person checks each date.

## Screens

- **Calendar** (menu: Calendar → Calendar): an agenda grouped by day, for a
  week, four weeks or three months, mine or everything, with appointments,
  deadlines and listings shown or hidden. Each entry shows its time and,
  when it is not Sydney, its zone. An appointment opens in a dialog to edit;
  a deadline opens its page; a listing opens its proceeding.
- **Deadlines** (menu: Calendar → Deadlines): everyone's or mine, by due
  date (overdue, within a week or a month, reminders), status, and "not yet
  verified".
- **Deadline**: the date with its zone and source, who verified it, the
  actions open to the user (verify, change date with a reason, mark met,
  vacate or reopen with a reason), the details form, and the history of the
  date.
- **Proceeding**: four tabs (`?tab=`, see `web/src/layouts/usePageTabs.ts`).
  Listings with heard, adjourn and vacate and where each was adjourned from and
  to, and deadlines; orders with their obligations (verify, make deadline); filed
  documents with their status, and service; parties (with a contact search),
  matters and details. Each card is a component that makes its own changes through
  `useChanges.ts`, then has the page read the proceeding again.
- **Matter workspace → Deadlines card and Court proceedings card**: the
  matter's deadlines with an "Add deadline" form that asks for the source,
  and its proceedings with their next listing and an "Add proceeding" form.

## Tests

`tests/specs/integration/calendar/CalendarApiSpec.cfc` (12 specs):

- Deadlines: a source is required and kept; zones and times are checked; the
  date moves only by reschedule with a reason, keeping its time and zone and
  recording the previous date, zone and source; the same time in another
  spelling is not a change; four-eyes verification with a required version,
  a stale version refused, and re-verification after a source change (which
  writes a revision); met, vacated with a stored reason, reopened with a
  reason; overdue, unverified and "mine" lists.
- Proceedings: parties (duplicate and unknown role refused), linking and
  unlinking matters (the last one, or one with deadlines, refused 409); an
  adjournment keeps both listings and moves no deadline; an obligation needs
  a page reference, is verified by someone else, has its check cleared when
  the order's reference changes, becomes a verified deadline, and then
  freezes the order (delete and date change refused); filing and service
  kept apart, with a service's filing from the same proceeding only.
- The calendar: events, deadlines and listings for a day; "mine" and kinds;
  a span over 92 days refused.
- Walls: a walled matter's deadlines, proceeding, listings and events hidden
  from a denied user, and no walled-out staff made responsible; a proceeding
  shared with a walled matter stays hidden from those kept out of it, and a
  deadline naming it shows them no title.
- Firms: firm B gets 404 for firm A's deadlines (read, edit, verify,
  reschedule, complete, vacate, list by matter), proceedings (read, edit,
  list by matter, unlink), listings, orders (read, edit, delete),
  obligations (edit, delete, verify), filings, service and events; firm A
  cannot use firm B's staff or contacts; nothing changed afterwards.

Front end: `web/src/modules/calendar/__tests__/api.spec.ts` (legal dates
shown with their zone, day arithmetic, deadline badges, who may verify a
deadline or an obligation, labels, grouping by day, and the listing history
of adjournments).

## Not built yet

- A `courts` / `court_locations` reference table (plan A06 or B11): court
  names are free text.
- Document links on filings and service (group 11, documents).
- Email or SMS reminders: there is no notifications module yet. Reminders
  are shown in the app only.
- A per-firm home time zone: "today" is Sydney's.
- An iCal feed or sync with Outlook or Google calendars.
- Rule-based deadline calculation: deliberately never. A person enters each
  date with its source and a second person verifies it.
- A duplicate court file number answers 409 even when the existing
  proceeding is hidden by a wall, which tells a walled-out user that the firm
  acts in that case. Accepted for now; the unique key keeps file numbers
  clean.
