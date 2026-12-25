# Feature checklist

Every point of the product plan, and where it stands. One list, so nothing is
lost. How to use what is built: the [user guide](user-guide/README.md). How it
is built: [docs/architecture/](architecture/README.md).

| Mark | Meaning |
| :---: | --- |
| ✅ | Built, and usable on screen |
| 🟡 | Partly built. The note says what is missing |
| ⬜ | Not built |
| ⏸ | Held back on purpose until a legal or product question is answered |
| 🚫 | Decided against |

"No screen" means the server can do it but there is no button for it yet.

**Keeping this in step.** Any change that adds, removes or changes a feature
updates this file (the item and the [changelog](#changelog)) and its user guide
page in the same commit. Item numbers never change or get reused; add new ones
at the end of their table. Database tables are tracked separately in
[plan/TABLES.md](plan/TABLES.md).

## At a glance

| Module | Stands at | Guide |
| --- | :---: | --- |
| [A01 Firm management](#a01-firm-management) | 🟡 | [Firm, staff and access](user-guide/firm-staff-and-access.md) |
| [A02 Staff management](#a02-staff-management) | 🟡 | [Firm, staff and access](user-guide/firm-staff-and-access.md) |
| [A03 Users and access](#a03-users-and-access) | 🟡 | [Firm, staff and access](user-guide/firm-staff-and-access.md) |
| [A04 Contacts and identity](#a04-contacts-and-identity) | 🟡 | [Contacts and clients](user-guide/contacts-and-clients.md) |
| [A05 Clients](#a05-clients) | ✅ | [Contacts and clients](user-guide/contacts-and-clients.md) |
| [A06 Setup](#a06-setup) | 🟡 | [Setup](user-guide/setup.md) |
| [A07 Notifications](#a07-notifications) | 🟡 | [Getting started](user-guide/getting-started.md#reminder-emails) |
| [B01 Client intake](#b01-client-intake) | 🟡 | [Enquiries](user-guide/enquiries-and-conflicts.md) |
| [B02 Conflict checks](#b02-conflict-checks) | ✅ | [Enquiries](user-guide/enquiries-and-conflicts.md) |
| [B03 Engagement](#b03-engagement) | 🟡 | [Matters](user-guide/matters.md#record-the-engagement) |
| [B04 Matters](#b04-matters) | 🟡 | [Matters](user-guide/matters.md) |
| [B05 Workflows](#b05-workflows) | ✅ | [Tasks and workflows](user-guide/tasks-and-workflows.md) |
| [B06 Tasks](#b06-tasks) | 🟡 | [Tasks and workflows](user-guide/tasks-and-workflows.md) |
| [B07 Calendar and deadlines](#b07-calendar-and-deadlines) | 🟡 | [Calendar](user-guide/calendar-and-deadlines.md) |
| [B08 Documents](#b08-documents) | 🟡 | [Documents](user-guide/documents-and-templates.md) |
| [B09 Document automation](#b09-document-automation) | 🟡 | [Documents](user-guide/documents-and-templates.md) |
| [B10 Communications](#b10-communications) | 🟡 | [Emails, calls and file notes](user-guide/communications.md) |
| [B11 Court proceedings](#b11-court-proceedings) | 🟡 | [Court proceedings](user-guide/court-proceedings.md) |
| [B12 Matter closure](#b12-matter-closure) | 🟡 | [Matters](user-guide/matters.md#close-a-matter) |
| [C01 Costs and agreements](#c01-costs-and-agreements) | 🟡 | [Billing](user-guide/billing.md) |
| [C02 Time recording](#c02-time-recording) | 🟡 | [Billing](user-guide/billing.md) |
| [C03 Disbursements](#c03-disbursements) | 🟡 | [Billing](user-guide/billing.md) |
| [C04 Invoices and payments](#c04-invoices-and-payments) | 🟡 | [Billing](user-guide/billing.md) |
| [C05 Trust accounting](#c05-trust-accounting) | 🟡 | [Trust money](user-guide/trust.md). **Not for real trust money yet** |
| [E01 Wills and estate planning](#e01-wills-and-estate-planning) | 🟡 | [Wills and estates](user-guide/wills-and-estates.md) |
| [E02 Probate](#e02-probate) | 🟡 | [Wills and estates](user-guide/wills-and-estates.md#follow-a-probate-application) |
| [E03 Estate administration](#e03-estate-administration) | 🟡 | [Wills and estates](user-guide/wills-and-estates.md#record-assets-and-debts) |
| [D03 Audit](#d03-audit) | ✅ | [Firm, staff and access](user-guide/firm-staff-and-access.md#see-who-changed-what) |
| [F03 Reports](#f03-reports) | 🟡 | [Reports](user-guide/reports.md) |
| [G01 AI foundation](#g01-ai-foundation) | 🟡 | [AI providers](user-guide/ai-providers.md) |
| [Everything else in the plan](#modules-not-started) | ⬜ | |

## Foundation

### A01 Firm management

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A01.1 | Many firms on one system, each seeing only its own data | ✅ | Tested for every module |
| A01.2 | Each firm on its own web address | ✅ | |
| A01.3 | Change the firm's name, time zone and locale | ✅ | |
| A01.4 | Offices, departments and job titles | ✅ | |
| A01.5 | Manage the firm's web addresses | 🟡 | Shown only. No way to change them |
| A01.6 | Firm settings | 🟡 | Stored, but only the trust setting (C05.22) has a screen |
| A01.7 | Create a new firm from a screen | ⬜ | Done by a script |
| A01.8 | Delete a firm | ⬜ | Needs each module to remove its own records first |
| A01.9 | Use the firm's own time zone for "today" | ⬜ | "Today" is Sydney's; escalation uses the server's |
| A01.10 | Export all of a firm's data | ✅ | A ZIP of every record as JSON and every stored file, without sign-in secrets. Owners only by default; kept 24 hours |
| A01.11 | Import existing contacts, clients and open matters | ✅ | From an Excel template, with a preview, duplicates to decide, and undo until a record is used. Not closed matters, documents, deadlines, tasks, unpaid invoices or trust balances. [Guide](user-guide/importing-your-data.md) |

### A02 Staff management

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A02.1 | Staff records, with or without a login | ✅ | |
| A02.2 | Staff in several offices and departments | ✅ | |
| A02.3 | Practising certificates kept as history | ✅ | |
| A02.4 | Inactive staff keep their past work | ✅ | |
| A02.5 | Reminders before a certificate expires | ✅ | 60, 30 and 7 days before, and on the day it has expired, to the holder and to everyone who can update staff |
| A02.6 | Dated history of office and department moves | ⬜ | |

### A03 Users and access

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A03.1 | Sign in and sign out; 12-hour sessions | ✅ | |
| A03.2 | Add, change and deactivate users; reset passwords | ✅ | |
| A03.3 | Roles with chosen permissions | ✅ | |
| A03.4 | A firm cannot lock itself out (always one active owner) | ✅ | |
| A03.5 | Two people editing the same record cannot overwrite each other | ✅ | |
| A03.6 | Multi-factor sign-in | ✅ | Two-step with an authenticator app, ten recovery codes; a firm can require it. Needs `TWO_STEP_ENCRYPTION_KEY` on the server |
| A03.7 | Sign out after a short time idle | ✅ | 30 minutes unless the firm sets 5 to 240; a warning a minute before; across tabs |
| A03.8 | "Forgot password" and changing your own password | ✅ | Needs SMTP settings on the server to send the email |
| A03.9 | One login for several firms | 🚫 | One account per firm |

### A04 Contacts and identity

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A04.1 | People and organisations, with addresses, emails and phones | ✅ | |
| A04.2 | Former names and aliases kept and searched | ✅ | |
| A04.3 | ABN and ACN checked | ✅ | |
| A04.4 | Relationships between contacts | ✅ | |
| A04.5 | Archive; delete only if never a client | ✅ | Nor while on a matter under a legal hold |
| A04.6 | Identity checks, keeping only the last four characters | ✅ | |
| A04.7 | Who may instruct for an organisation | ✅ | |
| A04.8 | Merge duplicate contacts | ✅ | With a list of likely duplicates. Owners, and roles given Merge duplicate contacts. Cannot be undone. Two client records that both have bills or trust money cannot be merged |
| A04.9 | Reminders when an identity check is due for review | ✅ | 30 and 7 days before, and on the day, to whoever did the check |

### A05 Clients

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A05.1 | Make a contact a client, with a unique number | ✅ | |
| A05.2 | Former clients kept for conflict checks | ✅ | |
| A05.3 | Joint clients stay separate people | ✅ | |

### A06 Setup

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A06.1 | Practice areas, matter types and subtypes | ✅ | |
| A06.2 | Numbers that never repeat, with prefix and digits | ✅ | |
| A06.3 | List of Australian states and territories | 🟡 | No screen uses it yet |
| A06.4 | Refuse deleting a matter type that is in use | ✅ | By matters, subtypes or a keeping period |
| A06.5 | Settings that differ by state, with versions | ⏸ | Waits for the first checked rule that needs it |
| A06.6 | Which states and parties a matter type needs | ⬜ | |
| A06.7 | Year or office in numbers, such as 2026/00042 | ⬜ | When a firm asks |
| A06.8 | Ready-made practice areas for a new firm | ⬜ | |
| A06.9 | List of courts | ⬜ | Court names are typed |

### A07 Notifications

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| A07.1 | Reminders by email, sent once: tasks, deadlines, practising certificates, identity checks | ✅ | One email a morning per person, in the firm's time zone. Needs SMTP settings on the server |
| A07.2 | Turn reminder emails off for yourself | ✅ | On your profile |
| A07.3 | A failed email is tried again | ✅ | Hourly, up to five tries |
| A07.4 | Inbox of notifications in the app | ⬜ | Reminders show in Tasks and Deadlines |
| A07.5 | Text messages | ⬜ | |

## Legal work

### B01 Client intake

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B01.1 | Take an enquiry with its parties | ✅ | |
| B01.2 | Accept, decline or withdraw | ✅ | |
| B01.3 | Convert once into clients, never twice | ✅ | |
| B01.4 | Open the matter from the enquiry | ✅ | |
| B01.5 | Consultations | ✅ | |
| B01.6 | Practice area, matter type and assigned person on an enquiry | 🟡 | No screen |
| B01.7 | Link a party to an existing contact | ✅ | To a contact the conflict check found, so a [returning client](user-guide/legal-work-step-by-step.md#someone-comes-back) keeps one record |
| B01.8 | Questions for each matter type | ⬜ | |
| B01.9 | Web enquiry form for the public | ⬜ | |
| B01.10 | Reminders for urgent dates | ⬜ | Needs A07 |

### B02 Conflict checks

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B02.1 | Search clients, former clients, aliases, related people and other enquiries | ✅ | |
| B02.2 | A lawyer decides every check, even with no match | ✅ | |
| B02.3 | Consents recorded where needed | ✅ | |
| B02.4 | Changing the parties means checking again | ✅ | |

### B03 Engagement

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B03.1 | Engagement scope and acceptance | ✅ | Each client accepts separately. Does not judge whether it is adequate |
| B03.2 | Client instructions, with earlier ones kept | ✅ | |
| B03.3 | A change of scope replaces the engagement and keeps the old one | ✅ | |
| B03.4 | One engagement for several matters of the same clients | ✅ | Linked matters only, on screen |
| B03.5 | Attach the signed letter to a client's acceptance | ✅ | Keeps the exact version |

### B04 Matters

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B04.1 | Open only from a cleared enquiry | ✅ | Except matters brought in by an import (A01.11), which say so |
| B04.2 | Several clients, a team and other people | ✅ | |
| B04.3 | Status kept separate from stage | ✅ | |
| B04.4 | Parent, sub-matter and related matters | ✅ | |
| B04.5 | Groups for reporting | ✅ | No [report](#f03-reports) uses them yet |
| B04.6 | Custom fields per matter type | ✅ | |
| B04.7 | Timeline with notes | ✅ | |
| B04.8 | Ethical walls and restricted matters | ✅ | |
| B04.9 | Practice area, subtype and state on a matter | 🟡 | No screen |
| B04.10 | Choose a different primary client | ⬜ | |
| B04.11 | Require a new type's custom fields when the type changes | ⬜ | Asked for at the next save |
| B04.12 | Anti-money-laundering step when opening | ⏸ | Needs legal checking. See D01 |
| B04.13 | Overview and tabs on the matter page | ✅ | [What each tab holds](user-guide/matters.md#screens) |

### B05 Workflows

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B05.1 | Templates with stages, steps, timing and roles | ✅ | |
| B05.2 | Versions: running workflows keep theirs | ✅ | |
| B05.3 | Steps that depend on others or on a custom field | ✅ | |
| B05.4 | Start and cancel a workflow on a matter | ✅ | |

### B06 Tasks

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B06.1 | Tasks with assignees, priority and dates | ✅ | |
| B06.2 | Checklists, and tasks that wait for others | ✅ | |
| B06.3 | Approval by a second person | ✅ | |
| B06.4 | Escalation of late tasks to the supervisor | ✅ | |
| B06.5 | Reminders | ✅ | On screen, and by email to the assignees |
| B06.6 | Only the named approver may approve | ⬜ | Anyone with the permission can |

### B07 Calendar and deadlines

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B07.1 | Calendar of appointments, deadlines and hearings | ✅ | |
| B07.2 | Deadlines with a source and a second person's check | ✅ | |
| B07.3 | Every past date kept, with the reason | ✅ | |
| B07.4 | Australian time zones shown as set | ✅ | |
| B07.5 | Reminders | ✅ | On screen, and by email to the responsible person |
| B07.6 | Appointments on a matter or for a person | 🟡 | No screen |
| B07.7 | Outlook, Google or iCal sharing | ⬜ | Needs A08 |
| B07.8 | Work out legal dates from rules | 🚫 | A person enters and a second checks |

### B08 Documents

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B08.1 | Private upload and download, by matter | ✅ | |
| B08.2 | Every version kept, with restore | ✅ | |
| B08.3 | Approval of one exact version by a second person | ✅ | |
| B08.4 | Dangerous file types refused | ✅ | |
| B08.5 | Virus scanning | 🟡 | Built; production never serves an unscanned file, and the scanner's state shows on Firm details and `/api/v1/health`. **A scanner must be installed before going live**: see [setup](setup.md). Files stored while it was missing or down can be scanned again, one at a time or all at once |
| B08.6 | Link a document to a related one | 🟡 | No screen |
| B08.7 | Encrypted storage and cloud storage (S3) | ⬜ | |
| B08.8 | Record of who downloaded what | ⬜ | |
| B08.9 | Search inside documents | ⬜ | |

### B09 Document automation

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B09.1 | Templates and clauses, drafted then approved | ✅ | |
| B09.2 | Fields, conditions, repeats and typed answers | ✅ | Includes the answers of a will |
| B09.3 | Word and PDF output | ✅ | |
| B09.4 | Generate again with the same result | ✅ | |
| B09.5 | Bold, tables and numbering in templates | ⬜ | |

### B10 Communications

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B10.1 | Save an email on a matter from its file, with its attachments | ✅ | .eml, and .msg from Outlook. The original is kept. Not yet tried with a file from a real Outlook |
| B10.2 | Record phone calls: who, when, how long, and what was said | ✅ | |
| B10.3 | Write file notes of meetings and advice | ✅ | |
| B10.4 | One list of all of these on the matter, with search | ✅ | Does not search inside attachments |
| B10.5 | Entries never edited or deleted: corrected by a new one, or withdrawn with a reason | ✅ | |
| B10.6 | Save an attachment as a document of the matter | ✅ | |
| B10.7 | Connect to Outlook or Gmail so emails are saved without a file | ⬜ | Needs the firm to choose which, and an account to connect |
| B10.8 | Send email from the software | ⬜ | |
| B10.9 | Group an email with its replies | ⬜ | |
| B10.10 | A client's history across all their matters | ⬜ | |

### B11 Court proceedings

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B11.1 | Proceedings with parties and representatives | ✅ | |
| B11.2 | Listings; adjournments keep the old date | ✅ | |
| B11.3 | Orders, with each requirement checked then made a deadline | ✅ | |
| B11.4 | Filing and service as separate records | ✅ | |
| B11.5 | One proceeding for several matters | 🟡 | No screen to link a second matter. The page says there is |
| B11.6 | Correct an order, obligation or service record | 🟡 | No screen. Remove and add again |
| B11.7 | Attach the document to a filing or service record | ⬜ | |
| B11.8 | Say who from the firm appears at a listing | ✅ | |

### B12 Matter closure

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| B12.1 | Close and reopen a matter | ✅ | Needs the Close matters permission |
| B12.2 | Closing checks: tasks, deadlines, trust, unpaid bills | ✅ | Also proceedings, unbilled work, sub-matters, original documents, wills, safe custody and estates |
| B12.3 | History of each closing and reopening | ✅ | |
| B12.4 | Closing checks the firm defines itself | ⬜ | |
| B12.5 | How long to keep a closed file, and a list of those past it | ✅ | The firm enters its own periods. None is built in, as they need legal checking |
| B12.6 | A closed matter takes no new or reopened tasks and deadlines, and no new workflows, proceedings, time, disbursements, engagements or instructions | ✅ | Also when saved in the same instant as the closing |
| B12.7 | Legal holds that stop records being removed | ✅ | Covers court records, calendar events, signed letters, originals in safe custody, estate records, and emails, calls and file notes. Releasing needs its own permission |
| B12.8 | Dispose of a file once its period ends, with approval | ⏸ | Needs legal checking. Nothing is destroyed today |

## Money

### C01 Costs and agreements

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| C01.1 | Hourly rates with history | ✅ | |
| C01.2 | Charging rules: hourly or fixed fee | ✅ | "No charge" has no screen |
| C01.3 | Estimates, with a warning when passed | ✅ | |
| C01.4 | Records of costs disclosure | ✅ | Does not judge whether it was adequate |
| C01.5 | Costs agreements, signed and superseded | ✅ | |
| C01.6 | Link the document to a disclosure or agreement | 🟡 | No screen |

### C02 Time recording

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| C02.1 | Record time by hand or with a timer | ✅ | |
| C02.2 | Rate fixed when recorded, rounded to the unit | ✅ | |
| C02.3 | Change, adjust or write off time | ✅ | |
| C02.4 | Record time for someone else | 🟡 | No screen |
| C02.5 | Split one entry over several invoices | ⬜ | |

### C03 Disbursements

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| C03.1 | Disbursements with GST and who paid | ✅ | |
| C03.2 | Ones paid by trust or the client are never billed | ✅ | |
| C03.3 | Change or write off a disbursement | 🟡 | No screen |
| C03.4 | Attach receipts | 🟡 | No screen |

### C04 Invoices and payments

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| C04.1 | Draft from unbilled work; the same item cannot be billed twice | ✅ | |
| C04.2 | Issue once, then fixed | ✅ | |
| C04.3 | Credit notes | ✅ | |
| C04.4 | Payments, split over invoices, and reversed | ✅ | |
| C04.5 | Choose which unbilled items to draft | ✅ | |
| C04.6 | Invoice as a PDF, and emailing it | ✅ | Emailing needs SMTP set up. The wording is the firm's own |
| C04.7 | Bill and tax invoice content checked against the law | ⏸ | A lawyer must check until then |
| C04.8 | Refunds, interest and statements of account | ⬜ | |
| C04.9 | Protect credit notes against a double click | ⬜ | Invoices and payments have it |

### C05 Trust accounting

**Not for real trust money** until C05.23 and C05.24 are done.

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| C05.1 | General trust accounts | ✅ | |
| C05.2 | A ledger per person per matter | ✅ | |
| C05.3 | Numbered receipts, payments and transfers | ✅ | |
| C05.4 | A ledger can never be overspent | ✅ | |
| C05.5 | Written authority needed to take money out | ✅ | |
| C05.6 | Wait 7 business days before taking costs on a bill | ✅ | Day count to be checked against current rules |
| C05.7 | A second person authorises each payment | ✅ | |
| C05.8 | Pay the firm's invoice from trust | ✅ | |
| C05.9 | Corrections by reversal only | ✅ | |
| C05.10 | Monthly three-way reconciliation, reviewed by a second person | ✅ | |
| C05.11 | Late entries and late reconciliations shown | ✅ | |
| C05.12 | Public holidays list | ✅ | Entered by the firm each year |
| C05.13 | Record that a statement was given | 🟡 | Does not produce the statement |
| C05.14 | Link a document to an authority | 🟡 | No screen |
| C05.15 | Second person for transfers and reversals | ⬜ | |
| C05.16 | What follows a client's objection to a bill | ⬜ | Revoke the authority by hand |
| C05.17 | Printed receipts, cheques, EFT files and statements | ⬜ | |
| C05.18 | Bank import and tracking each unpresented cheque | ⬜ | Entered as totals |
| C05.19 | Monthly printouts, backups and keeping records 7 years | ⬜ | |
| C05.20 | Controlled money, transit money, statutory deposit | ⬜ | |
| C05.21 | Law Society reports and external examiner access | ⬜ | |
| C05.22 | Sole practitioner may authorise their own payments | ✅ | Off until the firm turns it on |
| C05.23 | Law Society assessment of the software | ⬜ | Outside the code. Needed before live use |
| C05.24 | Review by a trust accounting specialist | ⬜ | Outside the code. Needed before live use |
| C05.25 | Reminders before a trust deadline | ⬜ | Needs A07 |

## Wills and estates

### E01 Wills and estate planning

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| E01.1 | Will instructions: background, funeral and other wishes | ✅ | One will per person |
| E01.2 | Executors, trustees, guardians and substitutes | ✅ | |
| E01.3 | Gifts, with a condition and what happens if it is not met | ✅ | |
| E01.4 | Shares of what is left, as exact fractions | ✅ | Must make one whole before approval |
| E01.5 | Approve, record signing and witnesses, retire | ✅ | Whether it was validly signed is for the lawyer |
| E01.6 | Safe custody register, with release on an authority | ✅ | Refused during a legal hold |
| E01.7 | Put the answers into a will document | ✅ | Word and PDF, from your own approved template. Later changes can go in as a new version |
| E01.8 | Link the exact signed document to the will | ✅ | A later version does not move it |
| E01.9 | Powers of attorney and similar documents | 🟡 | Held in safe custody; no instructions of their own |

### E02 Probate

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| E02.1 | Estate of someone who has died, with or without a will here | ✅ | |
| E02.2 | Several matters on one estate | ✅ | Seen only by those who see all of them |
| E02.3 | Applications: notice, lodging, refusal, withdrawal | ✅ | |
| E02.4 | Questions from the court, and their answers | ✅ | |
| E02.5 | Grants, including one obtained elsewhere | ✅ | |
| E02.6 | Reminder to answer the court | ✅ | As a legal deadline, checked by a second person, met when answered. On screen and by email |
| E02.7 | Court forms and online lodgement | ⬜ | |

### E03 Estate administration

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| E03.1 | Assets, with each valuation and its source | ✅ | Joint assets can be kept out of the estate |
| E03.2 | Debts and claims | ✅ | Pending a lawyer's review: staff can reject a debt without anyone approving it, which frees money for beneficiaries. Hold money back until paid or rejected |
| E03.3 | Estate account: sales, income, expenses, debts, payments | ✅ | Double entry. Never edited, only reversed. Not the trust account |
| E03.4 | Beneficiaries, checked by someone who may approve | ✅ | |
| E03.5 | Distribution plans, with an amount held back | ✅ | Cannot pay more than is left after debts |
| E03.6 | Hand an asset over as it is | ✅ | Pending a lawyer's review: unpaid debts do not block handing an asset over. The form shows what is owed |
| E03.7 | Sell part of an asset | ⬜ | Record it as two assets |
| E03.8 | Fill in beneficiaries from the will | ⬜ | |
| E03.9 | Printed estate account for beneficiaries | ✅ | A PDF for everyone, or one beneficiary's copy that names no other. As it stands today. Not a court form: what it must show by law needs checking by a lawyer |
| E03.10 | Tax, interest and commission | ⬜ | Needs legal checking |

## Governance

### D03 Audit

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| D03.1 | Every change logged: who, when, before and after | ✅ | |
| D03.2 | Screen to read the log | ✅ | Settings › Change log. Owners, and roles given View the change log. Leaves out what an ethical wall hides |
| D03.3 | Log entry saved in the same step as a money posting | ✅ | If the entry cannot be saved, nothing is posted. Other changes are still logged just after they are saved |

## Reports

### F03 Reports

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| F03.1 | Unpaid bills by age, by client | ✅ | As at today only |
| F03.2 | Time per person, and what became of it, for any dates | ✅ | |
| F03.3 | Matters by status, by lawyer, type, practice area or stage | ✅ | |
| F03.4 | Every report as an Excel file | ✅ | |
| F03.5 | Saved, scheduled or emailed reports, and choosing columns | ⬜ | |

## AI

### G01 AI foundation

| No. | Feature | | Note |
| --- | --- | :---: | --- |
| G01.1 | AI providers, each with the firm's own API key, model and order | ✅ | OpenAI, Anthropic (Claude), Google Gemini, Mistral, DeepSeek, xAI, Groq, and any OpenAI-compatible service. Owner only by default. The key is stored encrypted and never shown again |
| G01.2 | Test a provider, and choose from the models its key can use | ✅ | Spends nothing: it only asks for the list of models |
| G01.3 | Only providers that are switched on are used, in order; if one fails the next is tried | 🟡 | No screen: nothing uses AI yet. Waits for G01.4 to G01.6 |
| G01.4 | Cost of each AI request, and a limit per firm | ⬜ | |
| G01.5 | A record of every AI request: who, what was sent, what came back | ⬜ | |
| G01.6 | Personal details removed before anything is sent | ⬜ | Needed before any client document is sent to a provider |

## Modules not started

| Module | What it will do | |
| --- | --- | :---: |
| A08 Integrations | Connections to other systems | ⬜ |
| C06 Office accounting | Link to Xero or MYOB; no ledger of our own | ⬜ |
| D01 Legal compliance | Required controls and evidence, including anti-money-laundering | ⬜ |
| D02 Risk | Risks, incidents and undertakings | ⬜ |
| D04 Records governance | Approved disposal. Keeping periods and legal holds are built: see [B12](#b12-matter-closure) | ⏸ |
| E04 Conveyancing | Purchase, sale and settlement | ⬜ |
| E05 Family law | Parenting and property workflows | ⬜ |
| E06 Litigation | Evidence, chronology and offers | ⬜ |
| E07 Commercial | Transactions, due diligence, completion | ⬜ |
| E08 Employment | Agreements and disputes | ⬜ |
| E09 Immigration | Applications and evidence | ⬜ |
| F01 Client portal | Clients see what the firm publishes to them | ⬜ |
| F02 Business development | Leads and referrers, before intake | ⬜ |
| F04 Research and knowledge | Internal know-how and citations | ⬜ |
| F05 Management dashboard | Each person's deadlines, hearings and tasks, unpaid bills and trust money are [on the dashboard](user-guide/getting-started.md#the-dashboard). Firm-wide numbers are in [Reports](#f03-reports). Choosing what to show is not built | 🟡 |
| G02 Document intelligence | Read documents into data a person reviews | ⬜ |
| G03 Legal AI assistant | Answers from what the user may see | ⬜ |
| G04 Knowledge retrieval | Search with sources | ⬜ |
| G05 AI agents | Proposed actions a person approves | ⬜ |
| G06 AI communication | Calls and notes, with consent | ⬜ |

What comes next is not decided. See
[architecture/overview.md](architecture/overview.md#6-delivery-groups).

## Changelog

Newest first.

| Date | What changed | Items |
| --- | --- | --- |
| 25 Dec 2026 | Pages use the full width of the window beside the menu | |
| 24 Dec 2026 | Simpler court case and contact pages: a case is under four tabs, and a contact reads as plain text until **Edit** | A04, A05, B11 |
| 24 Dec 2026 | Simpler screens: the menu is down the left with set-up pages under Settings, and a matter's page opens on an overview with tabs. Forms open only when asked for | B04.13 |
| 22 Dec 2026 | Choose who from the firm is going to a hearing | B11.8 |
| 22 Dec 2026 | A returning client keeps their existing record: choose the match on the enquiry's conflict check. Needs a restart | B01.7 |
| 22 Dec 2026 | User guide: [legal work, step by step](user-guide/legal-work-step-by-step.md), from enquiry to closed file, and [what differs for each kind of work](user-guide/legal-work-by-type.md) | |
| 22 Dec 2026 | Print an estate's account for its beneficiaries, or a copy for one of them. Needs a restart | E03.9 |
| 22 Dec 2026 | Merge duplicate contacts, with a list of likely ones and a comparison first. Needs `box migrate up` and a restart | A04.8 |
| 22 Dec 2026 | A screen showing who changed what, with the values before and after, for owners and roles given View the change log. Needs `box migrate up` and a restart | D03.2 |
| 22 Dec 2026 | Reminders by email and on the dashboard before practising certificates end and when identity checks fall due. Needs `box migrate up` and a restart | A02.5, A04.9, A07.1, F05 |
| 22 Dec 2026 | Reports: unpaid bills by age, time per person and matters by status, each with an Excel file. The first two are for owners and roles given View money reports. Needs `box migrate up` and a restart | F03 |
| 22 Dec 2026 | Invoices as PDFs, emailed to the client; choose which work goes on a bill; correct or write off time on screen. Needs `box migrate up` | C02.3, C04.5, C04.6 |
| 22 Dec 2026 | Import a firm's existing contacts, clients and open matters from an Excel template, with preview and undo. Needs `box migrate up` and a server restart (a data source setting changed) | A01.11, B04.1 |
| 22 Dec 2026 | Emails, phone calls and file notes on a matter, in one list. Needs `box migrate up` | B10 |
| 22 Dec 2026 | Unassigned deadlines and hearings on a matter with no responsible lawyer are shown to the firm's owners | F05, B07 |
| 22 Dec 2026 | Dashboard and Deadlines: deadlines and hearings with nobody on them are shown to the matter's responsible lawyer | F05, B07 |
| 22 Dec 2026 | Dashboard: each person's own deadlines, hearings and tasks, with unpaid bills and trust money for those allowed to see them | F05 |
| 21 Dec 2026 | Task and deadline reminders are emailed once to the people they are for; each person can turn them off | A07.1, A07.2, A07.3, B06.5, B07.5, E02.6 |
| 21 Dec 2026 | AI providers: each firm adds its own keys for OpenAI, Claude, Gemini and others, tests them, and chooses which are on and in what order | G01.1, G01.2, G01.3 |
| 21 Dec 2026 | Scan again files stored while the malware scanner was missing or down: one file, or all the firm's waiting files from Firm details | B08.5 |
| 21 Dec 2026 | Only an owner can reset an owner's two-step sign-in | A03.6 |
| 21 Dec 2026 | Setting for a proxy or load balancer in front of the server, so the password-reset limit counts each visitor, not the proxy (off until set) | A03.8 |
| 21 Dec 2026 | Virus scanner status on Firm details and the health check; production ignores the allow-unscanned setting; ClamAV set-up written down | B08.5 |
| 21 Dec 2026 | Export a firm's data as a ZIP, for the owner, deleted after 24 hours | A01.10 |
| 21 Dec 2026 | Forgot password by email link, and changing your own password | A03.8 |
| 21 Dec 2026 | Sign out when idle, with a warning first; each firm sets the time | A03.7 |
| 21 Dec 2026 | Two-step sign-in with an authenticator app; a firm can require it, and an admin can reset it | A03.6 |
| 21 Dec 2026 | Two estate rules marked as awaiting a lawyer's review: rejecting a debt alone, and handing over an asset while debts are unpaid | E03.2, E03.6 |
| 21 Dec 2026 | The signed copy of a will, and a deadline to answer the court | E01.8, E02.6 |
| 20 Dec 2026 | Generate a will document from the will's answers | E01.7, B09.2 |
| 20 Dec 2026 | Group 15: wills, safe custody, probate and estate administration | E01, E02, E03, B12.2 |
| 20 Dec 2026 | How long closed files are kept, legal holds, and the signed letter attached to an engagement | B03.5, B12.5, B12.7, A06.4 |
| 20 Dec 2026 | A closed matter refuses reopened tasks and deadlines, and new court proceedings | B12.6 |
| 20 Dec 2026 | New work can no longer land on a matter in the instant it closes | B12.6 |
| 20 Dec 2026 | Group 14: engagement, client instructions, and closing with checks. Closing now needs its own permission | B03, B12 |
| 20 Dec 2026 | Invoices, credits, payments and trust postings are saved together with their log entry | D03.3 |
| 20 Dec 2026 | User guide and this checklist added | |
| 20 Dec 2026 | Trust: a sole practitioner may authorise their own payments, if the firm allows it | C05.22 |
| 20 Dec 2026 | Trust: second person for payments, the wait before costs, holidays, late records | C05.6, C05.7, C05.11, C05.12 |
| 19 Dec 2026 | Group 13: trust accounting | C05 |
| 16 Dec 2026 | Group 12: costs, time, disbursements, invoices and payments | C01 to C04 |
| 16 Dec 2026 | Group 11: documents and document automation | B08, B09 |
| 16 Dec 2026 | Group 10: calendar, deadlines and court proceedings | B07, B11 |
| 16 Dec 2026 | Group 9: workflows and tasks | B05, B06 |
| 15 Dec 2026 | Group 8: matters and ethical walls | B04 |
| 15 Dec 2026 | Group 7: enquiries, conflict checks and identity | B01, B02, A04 |
| 15 Dec 2026 | Groups 5 and 6: setup, staff, contacts and clients | A02, A04 to A06 |
| 13 Dec 2026 | Group 4: sign-in and admin screens | A01, A03 |
| 13 Dec 2026 | Group 3: users, roles, sign-in and the change log | A03, D03 |
| 13 Dec 2026 | Groups 1 and 2: project skeleton, many firms on one system | A01 |
