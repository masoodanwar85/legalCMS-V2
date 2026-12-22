# Imports (A01.11)

A firm that starts using LegalCMS brings its contacts, clients and open matters
with it from an Excel template, instead of typing them again.

Module: `app/modules/imports`, on top of `core`, `setup`, `clients`, `matters`
and `documents` (its upload rules). Web: `web/src/modules/imports`.

    upload ─> preview ─(choices, corrected file)─> preview ─run─> running ─> imported ─undo─> undone
                                                      ^               │
                                                      └── any failure ┘

## Tables

| Table | Holds |
| --- | --- |
| `data_imports` | One upload: its status, who, the rows read and the choices made (emptied once imported), the counts, and what pointed at its records when it finished |
| `data_import_records` | Each contact, client and matter an import made, the version it had, and the row it came from |

`matters.origin` is `enquiry` or `import`.

## Decisions

- **An imported matter has no conflict check here, and says so.** This is the one
  way to a matter other than a cleared enquiry
  ([matters.md](matters.md)). Only someone with `data.import` can use it, they
  must confirm that the firm already acts on every matter in the file
  (`confirmed_acting`), and the matter carries a tag and a timeline entry.
  `MatterService.bringOver` is the only code that does it.
- **Nothing is saved until everything is right.** The preview is worked out anew
  on every look, by `ImportPlanner`, from the rows, the choices and the firm's
  records as they are now. The import plans once more inside its transaction,
  so what someone added in the meantime cannot make a duplicate.
- **All or nothing.** One transaction saves every record with its change log
  entry. It runs in a thread, because a full file takes minutes; the screen asks
  how it is going. A run whose server died is a preview again after an hour.
- **Nobody is merged by guesswork.** A row that shares a name, email, phone or ABN
  with a contact, or with an earlier row, waits for a person to choose: the same,
  someone else, or leave it out. "The same" changes nothing on the record that is
  here, except to make it a client when the row says so.
- **Former clients come too**, because conflict checks only find people who are in
  the system.
- **Numbers.** The firm's own are kept. The counters move past the highest one
  that has the firm's prefix (`SetupService.reserveNumbers`), never backwards.
  Numbers for the rest are set aside before the long transaction starts, so nobody
  waits for one while it runs; an import that fails skips them.
- **Undo is the one exception to "clients and matters are never deleted".** It
  deletes what the import made, all of it, and only while none of it has been
  touched: every record must have the version it was made with, and every foreign
  key in the database that points at one must count the same rows as when the
  import finished (`ImportLookupRepository.referencesTo` finds them itself, so a
  new module is covered without doing anything). The change log keeps what each
  record held.
- **A preview is its uploader's alone** (404 to everyone else): it lists the firm's
  whole client base. Finished imports show to everyone with the permission, as
  counts only. A firm export leaves the rows of a preview out.
- **A matter number behind a wall still counts as used**, and the preview says so: a
  number is unique in the firm. Its title is not matched or shown.
- **Restricted matters** let in the importer and the responsible lawyer. Someone
  kept out of one cannot undo the import that made it.
- **Dates are never guessed.** Day first, four-digit year, or a real Excel date.
  The template's date cells are text on purpose: given a date format, Excel on a
  computer set to US dates turns a typed 01/02/2020 into 2 January.
  A client with no "Client since" is recorded from today, and a former one from the
  day they stopped.
- **Closed matters are refused**, and so are open matters for a former client.
- **Required custom fields are left empty**, with a note in the preview: the
  template does not have them.

## Reading and writing Excel

`XlsxReader` and Core's `XlsxWriter` handle .xlsx themselves: a ZIP of XML, read as a
stream with DTDs switched off, and limits on parts and unpacked size, because
the file comes from outside. No library was added, and ColdFusion's own
spreadsheet package is optional on a server. `ImportTemplate` holds the one list
of columns that makes the template and reads it back. It puts back the leading
zeros Excel drops from phone numbers, ABNs, ACNs and postcodes.

**`clob` must be on for the datasource** (it is, in `.cfconfig.json`). Without it
ColdFusion returns only the first 64,000 characters of a long column and says
nothing.

Checked with files written by openpyxl and by the app, and with the template
filled in and saved by Excel for Mac and by LibreOffice. On a development machine
the largest file (5,000 people, 2,500 matters) previews in about 7 seconds;
importing takes about 30 ms a record.

## Endpoints

All need `data.import`.

| Method and path | |
| --- | --- |
| `GET /data-import-template` | The blank workbook, with the firm's matter types and staff to pick from |
| `GET /data-imports` | Finished ones, and the caller's own unfinished one |
| `GET /data-imports/:id` | With every row, while it is a preview |
| `POST /data-imports` | Multipart `file`. Replaces the caller's preview; choices about unchanged rows are kept |
| `POST /data-imports/:id/decide` | `{ people: { "14": { choice, match? } }, matters: { … } }`; `choice` is `same`, `different`, `skip` or empty |
| `POST /data-imports/:id/run` | `{ confirmActing }`. 202 |
| `POST /data-imports/:id/undo` | 409 once any of it has been changed or used |
| `DELETE /data-imports/:id` | A preview only |

`data.import` goes to the owner role only.

## Tests

- `tests/specs/integration/imports/ImportsApiSpec.cfc`
- `tests/specs/unit/imports/WorkbookSpec.cfc`
- `web/src/modules/imports/__tests__/imports.spec.ts`

## Not built yet

- Closed matters, documents, deadlines, tasks, unpaid invoices, trust balances.
- Reading another system's own export (LEAP, Smokeball) without the template.
- Merging two contacts that are already here.
