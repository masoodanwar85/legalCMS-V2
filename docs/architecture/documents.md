# Documents and document automation (plan modules B08 and B09)

Group 11. The `documents` module, which depends on `core`, `clients` (its
value reader) and `matters` (the matter, its walls and its timeline).

It holds two things:

- **Documents of a matter**: uploaded or generated files, kept privately,
  with every version kept and never changed, a malware check on every file,
  and approval of one exact version.
- **Document automation**: templates and clauses whose text is drafted, then
  approved, then frozen; generation of a Word .docx and a PDF from approved
  text and approved merge fields only; and a snapshot of every generation so
  it can be run again and give the same .docx.

    document version: upload / generate / restore ──> version n+1 (never edited)
                      approve (someone else, sends the SHA-256 they reviewed) ──> approved, once

    template or clause text: draft ─approve─> approved ─(next approval)─> retired
                             only approved text generates; a retired version stays on file

    generation: approved template + approved clauses + merge values ──> snapshot (JSON + SHA-256)
                snapshot ──> .docx (original) + PDF (rendition) as a new document version
                regenerate(snapshot) ──> the same .docx, byte for byte (`reproduced: true`)

## Tables

| Table | Holds |
| --- | --- |
| `stored_files` | A file's bytes as we hold them: the storage key we chose, SHA-256, size, MIME type, extension, scan status (`pending`, `clean`, `infected`, `not_scanned`, `failed`) and when it was scanned |
| `documents` | A document of a matter: title, kind (`draft`, `executed`, `received`, `correspondence`, `evidence`, `other`), category, status (`active`, `final`, `archived`), an optional related document of the same matter, and the last version number taken |
| `document_versions` | Every version, numbered per document, with its source (`upload`, `generated`, `restored`), what it was restored from, a note, the SHA-256 of its original, who made it, and its approval: who, when, the hash approved and a note |
| `document_version_files` | The files of a version: its `original` and, for a generated version, a `pdf` rendition, with the name to show |
| `document_templates` | A precedent: name, category, description, the kind of document it makes, in use or not |
| `template_versions` | Its text, numbered, `draft`, `approved` or `retired`, with the text's SHA-256, a change note, the author and the approver |
| `clauses` | Reusable wording with a key (`revocation`) that templates use as `{{clause:revocation}}` |
| `clause_versions` | A clause's text, like `template_versions` |
| `engagement_documents` | The exact document version behind one client's acceptance of an engagement ([engagement-and-closure.md](engagement-and-closure.md)). A later version does not move it |
| `generation_runs` | One generation: the template version, the matter, the document version it made, the snapshot (JSON) and its hash, the hash of the .docx, and the run it repeats |

Every table has `firm_id`, and every child row uses a composite
`(x_id, firm_id)` key, so it can never point into another firm. Who did
something is a SET NULL key to `users` with the name kept beside it.

## Decisions

**Files are private and named by us.** Bytes live under `storage/documents`
(the `/storage` mapping, outside the `public` webroot, gitignored) at
`firm/<firm id>/<yyyy>/<mm>/<32 random hex>.<ext>`. The uploader's file name
is never part of a path; it is kept only to show and to name a download. A
key read back from the database is checked against that shape, and against
the requesting firm's own folder, before it becomes a path, and the store
refuses to work at all if its folder resolves inside the webroot. Each upload
is received into a staging folder of its own, under a fixed name, so two
uploads with the same file name can never meet and the uploader's name never
reaches the scanner. S3 can stand in later behind `FileStore`'s `put`, `pathOf`
and `remove`; the `.env.example` S3 settings are not used yet.

**Uploads are distrusted.** Ported from the hardened media upload in the CMS
project (`UploadPolicy`): an extension allow-list (pdf, docx, xlsx, pptx,
png, jpg, jpeg, txt, csv); the bytes must match (`%PDF`, PNG and JPEG
signatures; an Office file must be a real Office archive with its own part
folder, and one carrying macros, `vbaProject.bin`, is refused; text must
have no NUL bytes); the old OLE2 Office formats, SVG, archives and
executables are not accepted; 25 MB cap (`DOCUMENTS_MAX_UPLOAD_MB`). The
stored MIME type comes from the allow-list, never from the browser.

**Every file is scanned, and the scan decides downloads.** `FileScanner`
runs the command in `DOCUMENTS_SCAN_COMMAND` (for example ClamAV's
`clamdscan`, with `--fdpass` so the daemon can read our files) and reads its
verdict. Generated files are stored and scanned before the database
transaction opens, so a slow scan holds no connection. An infected upload is refused and not
kept. With no scanner configured a file is `not_scanned`, and it can be
downloaded only when `DOCUMENTS_ALLOW_UNSCANNED` is true, which it is by
default only when `ENVIRONMENT=development`. Anywhere else an unscanned file
stays closed until scanned, and `ENVIRONMENT=production` ignores the setting
altogether: **install a scanner before production** ([setup](../setup.md)).
`FileScanner.health()` scans a small temporary file (the answer is kept a
minute) and reports `ok`, `not_configured` or `not_answering` to Core's
`HealthRegistry`, which `GET /api/v1/health` and Firm › Firm details show.
A firm export carries only files `mayServe` allows.

**A file stored while the scanner was down can be scanned again.** Only
`not_scanned` and `failed` files (`pending` would be a scan still running): the repository's update has the
status in its `WHERE`, so an `infected` (or `clean`) file is never
overwritten, even by two rescans at once. `POST /document-files/:id/rescan`
does one file, with the same firm and wall checks as a download.
`POST /file-scans/rescan` does the firm's waiting files 25 at a time in id
order; the caller sends `nextAfterId` back until `done`, so a file that fails
again is not retried in the same run and no request is long. It is refused
unless `health()` says `ok`. Both write the earlier and new result to the
change log as `stored_file`, the bulk one file by file as each is recorded. A download does not rescan on its own: a GET
stays a read, and the scan's result stays in the change log.

**A version is never changed.** An upload, a generation or a restore takes
the next number (the document row is locked while it does), so two uploads
cannot share a number. Restoring version 2 makes a new version that points
at version 2's stored bytes; nothing is overwritten. A document is never
deleted; archive it instead (no new versions while archived).

**Approval is of exact bytes, by someone else.** The approver sends the
version and the SHA-256 they reviewed. Both must match the version, the
stored file is hashed again and must still match, a file that failed the
scan cannot be approved, and nobody approves a version they made. Because a
restore copies bytes forward under the restorer's name, a version whose
bytes the approver made in **any** version of the document counts as theirs
too. A version whose author has been removed cannot be approved: fail closed. An
approval is written once; a later version is never covered by it.

**Seen only through the matter.** Every read and write asks
`MatterAccessService` first, so a wall hides a matter's documents, files and
generation runs exactly as it hides the matter (404), and another firm's
document is "not found".

**Downloads are always attachments.** `GET /document-files/:id` sends the
file with `Content-Disposition: attachment`, `nosniff` and `no-store`, never
inline: a PDF opened inline can run script in some readers. The Vue app
fetches it with the bearer token and saves it.

**Templates use approved fields only.** A template names a field
(`{{matter.title}}`), never a table or a query. The fields are a list in
`MergeFields.cfc`, reviewed like any code. The template language
(`TemplateEngine`) can put in a field, keep or drop a passage
(`{{#if}} … {{#else}} … {{/if}}`, `{{#unless}}`), repeat a passage for each
client or team member (`{{#each clients}}{{item.name}}{{/each}}`), pull in a
clause and take text typed at generation (`{{input.executorName}}`). Lines
starting `# ` or `## ` become headings. Every name is checked when the text
is saved; a template whose clauses have no approved text cannot be approved.
Values are text, never markup: the .docx escapes them as XML and the PDF as
HTML.

**Another module can bring its own fields.** It registers them under one prefix
with `MergeFields.register()` in its `onLoad`, and passes their values to
`TemplateService.generate()` from its own endpoint. The estates module does this
for `will.`. A template that uses such fields is refused by the plain
`generate` endpoint, so it can never come out with the answers left blank, and
the template list says in `sources` which fields each template needs.

**Generation is reproducible.** A generation freezes what it used: the
template version and its text hash, each clause version and its hash, and
every merged value, as JSON with its own hash. A line break inside a value
becomes a space, so a typed value can never start a paragraph or a heading
the template does not have. The document is filled from
that frozen JSON, both the first time and when run again, so a regeneration
gives the same text. The .docx is written with fixed entry dates and order
and stored uncompressed (`DocxWriter`, built on `java.util.zip`; the server
runs in UTC), so the same text gives the same
bytes, and a regeneration reports `reproduced: true` when the new .docx has
the same SHA-256 as the first. A newer approved template does not change what
an old run used. The PDF carries its own creation date, so it is not byte
for byte the same; reproduction is proved on the .docx.

**Output is a .docx and a PDF.** Decided 16 December 2026: both. The .docx
is the original (what a lawyer edits); the PDF is a rendition kept on the
same version, made by ColdFusion's own `cfdocument`. That needs the
ColdFusion `document` package: `box.json` now installs it on a new server
(`cfpm install zip,mysql,document`), and an existing server needs
`box cfpm install document` once. Without it, generation fails as a server
error, logged with that instruction, rather than producing half the files.

## Endpoints

| Method and path | Permission | Does |
| --- | --- | --- |
| `GET /documents?matterId=` | `documents.view` | The matter's documents, each with its latest and approved version |
| `GET /documents/:id` | `documents.view` | One document with every version and its files, newest first |
| `POST /documents` | `documents.manage` | Multipart: `file`, `matterId`, `title`, `kind?`, `category?`, `description?`, `relatedDocumentId?`, `note?` |
| `PATCH /documents/:id` | `documents.manage` | Title, kind, category, description, status, related document |
| `POST /documents/:id/upload` | `documents.manage` | Multipart: `file`, `note?`. A new version |
| `POST /documents/:id/restore` | `documents.manage` | `{ versionId, note? }`. A new version copying an earlier one |
| `POST /documents/:id/approve` | `documents.approve` | `{ versionId, sha256, note? }` |
| `GET /document-files/:id` | `documents.view` | The file, as an attachment |
| `POST /document-files/:id/rescan` | `documents.manage` | Scan a waiting file again; infected or clean: 422 |
| `GET /file-scans` | `firm.settings.manage` | `{ waiting }`: how many of the firm's files wait for a scan |
| `POST /file-scans/rescan` | `firm.settings.manage` | `{ afterId? }`: scan a batch of them; `{ clean, infected, failed, nextAfterId, done, waiting }` |
| `GET /engagement-documents?matterId=` | `documents.view` | The signed letters of the matter's engagements |
| `POST /engagement-documents` | `documents.manage` | `{ acceptanceId, documentId, documentVersionId? }`: the latest version unless one is named, of a document on a matter the engagement covers |
| `DELETE /engagement-documents/:id` | `documents.manage` | Takes it off; the document stays. Refused while the matter is on a legal hold |
| `GET /document-templates[?active=true]` | `documents.view` | Templates; `meta.fields` is the field catalogue |
| `GET /document-templates/:id` | `documents.view` | With every version |
| `POST /document-templates` | `templates.manage` | `{ name, body, category?, description?, documentKind?, changeNote? }`: version 1, a draft |
| `PATCH /document-templates/:id` | `templates.manage` | Name, category, description, document kind, in use |
| `POST /document-templates/:id/draft` | `templates.manage` | `{ body, changeNote?, draftVersion? }` |
| `POST /document-templates/:id/approve` | `templates.manage` | `{ versionId, version? }` |
| `POST /document-templates/:id/generate` | `documents.manage` | `{ matterId, documentId?, title?, category?, inputs?, note? }`: a .docx and a PDF |
| `GET/POST/PATCH /clauses…`, `/clauses/:id/draft`, `/clauses/:id/approve` | as for templates | `clauseKey` is set once |
| `GET /generation-runs/:id` | `documents.view` | The run and its snapshot |
| `POST /generation-runs/:id/regenerate` | `documents.manage` | A new version of the same document; `reproduced` |

Errors: a refused file, an unknown field, a wrong hash or approving one's
own version are 422 with the field named; approving twice or reusing a
clause key 409; another firm's or a walled record 404; a file the scan does
not allow 422; PDF rendering not installed, a logged 500.

## Permissions

| Slug | Owner | Staff |
| --- | :---: | :---: |
| `documents.view` | ✓ | ✓ |
| `documents.manage` | ✓ | ✓ |
| `documents.approve` | ✓ | |
| `templates.manage` | ✓ | |

The owner can grant approval and template keeping to a solicitors' role.

## Screens

- **Matter page, Documents card**: the matter's documents with their latest
  and approved version; upload a document; generate one from an approved
  template, asking for each `input.` the template uses.
- **Document page** (`/documents/:id`): versions newest first with their
  files (download), who made each, the scan result and the approval with its
  hash; approve (with the full SHA-256 shown), restore, generate again, upload
  a new version; the document's details.
- **Setup › Document templates** (`/setup/templates`): templates and clauses,
  and a new one of each.
- **Template or clause page**: the draft's text, save and approve, the field
  catalogue beside it, details and the version history.

## Tests

`tests/specs/integration/documents/DocumentsApiSpec.cfc` (11 specs). Uploads
and downloads go over real HTTP to the running server, since multipart
cannot be mocked:

- uploads keep each version; an earlier version's bytes download unchanged;
- a renamed text file, an unknown type, a macro-carrying .docx and no file
  are refused and nothing is kept;
- approval: not by staff, not with a wrong hash, once only, not covering a
  later version, never one's own, never another document's version;
- restore makes a new version with the same bytes, and not onto itself;
- **an unauthorised download is denied**: no token 401, no permission 403,
  another firm 404 (or 403 with its token here), behind a wall 404;
- another firm cannot read, change, restore, approve or upload, nor pass
  this firm's version or document ids to its own documents;
- a walled document cannot be changed or restored;
- a restore cannot turn someone's own bytes into someone else's to approve;
- templates with an unknown field or an unclosed block are refused, and one
  naming a clause with no approved text cannot be approved;
- generation makes a .docx and a PDF with the fields, condition, list,
  clause and a typed input (`0012` kept as text) filled in; **regenerating
  after the template has a newer approved text gives the same .docx**
  (`reproduced`); walls and another firm stop both;
- another firm cannot read, change, draft, approve or list this firm's
  templates and clauses, generate onto this firm's matter or document, or
  regenerate this firm's run.

Web: `src/modules/documents/__tests__/api.spec.ts` and the upload and
download tests in `src/api/__tests__/client.spec.ts`.

## Not built yet

- **Encryption at rest** and **S3**: files are on local disk, protected by
  the operating system and kept out of the webroot.
- **Destruction** (plan D04): nothing deletes a document. Whatever does must call
  `LegalHoldService.requireNotHeld()` first.
- **Custody history of downloads**: changes are in the API change log, but
  a download is not logged yet.
- **Full-text search** of document contents.
- **Linking filings and service (group 10) to a document version**: they
  still name a document by title.
- **A ClamAV set-up on the Mac**: until one is configured, files are
  `not_scanned` and downloadable only in development.
- Rich formatting in templates (bold, tables, numbering): text and two
  heading levels only.
