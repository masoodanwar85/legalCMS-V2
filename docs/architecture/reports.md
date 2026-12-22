# Reports

The `reports` module: read-only reports across billing and matters, on screen
and as Excel files. Plan module F03, first part. How to use it:
[user guide](../user-guide/reports.md).

## No tables and no queries

`ReportService` adds up what the owning modules' services return for the user
asking. So a report agrees with the list it is a report of, and the walls rule
stays in one place (`MatterRepository.wallFilter`). The two queries that count or
add up in MySQL live with the tables they read:

| Report | Comes from |
| --- | --- |
| Unpaid bills by age | `InvoiceService.list( unpaid )`, the invoices behind the dashboard's total |
| Time per person | `TimeService.totalsByPersonAndMatter`, with the filters of `list` |
| Matters by status | `MatterService.countByStatus`, and `list` for the file |

The two reports about money need `reports.money`. Only the owner role gets it: the
firm chose to keep everyone's time and every client's debt, side by side, to
owners and whoever they allow. There is no built-in accounts role, so an owner
grants it to one of their own. It does not narrow `billing.view`, which still
opens the invoices and time entries themselves. Matters by status needs only
`matters.view`.

The plan's `report_definitions` and `report_runs`
tables are not built: there are no saved or scheduled reports to put in them.

## Endpoints

| Endpoint | Permission | Input |
| --- | --- | --- |
| `GET /api/v1/unpaid-bills-report` | `reports.money` | |
| `GET /api/v1/time-report` | `reports.money` | `from`, `to`; this month up to today without them |
| `GET /api/v1/matters-report` | `matters.view` | `by`: `lawyer` (default), `type`, `area`, `stage` |

Each answers with an .xlsx when sent `file=xlsx`. It is the same action, so the
file cannot end up with weaker permissions than the screen.

## Decisions

- **Age is days past the due date.** Due today is not overdue, as on the
  dashboard. The bands are 1 to 30, 31 to 60, 61 to 90 and over 90 days.
- **Today is Sydney's**, from billing's `Clock`.
- **As at today only.** What was owing on a past day would need every payment,
  reversal and credit replayed by date.
- **Billed time keeps its value when the bill is credited.** A credit note is
  against the invoice, not a time entry, so there is no honest way to share it
  out between people.
- **Time entries themselves are not in the file**, only their sums by person
  and matter: a large firm's year is more rows than a request should build.
- **Money is added with `Money`** (exact decimals), never as CFML numbers.
- **Names in the file are text cells**, so a matter titled `=1+1` is not run as a
  formula.

`XlsxWriter` moved from `imports` to Core, where both modules can use it, and can
now write numbers and dates.

## Tests

`tests/specs/integration/reports/ReportsApiSpec.cfc`: each report against the
list it comes from (after a payment, a reversal and a credit for bills), every
band's first and last day, permissions, walls and other firms on screen and in the
files, and the files read back.

## Not built

Reports as at a past date, choosing columns, saved and scheduled reports, trust
reports, and budgets or targets per person.
