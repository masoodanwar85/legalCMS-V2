# Communications (plan module B10)

What was said on a matter: emails, phone calls and file notes, in one list.
Emails come in as files; there is no mailbox connection yet.

Module: `app/modules/communications`, on top of `core`, `clients`, `matters`
and `documents`. Web: `web/src/modules/communications`.

## Tables

| Table | Holds |
| --- | --- |
| `communications` | One entry: `kind` (`email`, `call`, `file_note`), `source` (`typed`, `imported`), direction, when (UTC), subject, text, minutes, the entry it corrects, and who withdrew it, when and why |
| `communication_participants` | Who it was from, to, copied to, with, or who was present. Links to a contact when it is one of the matter's own people |
| `communication_files` | The original email, its attachments and files added later. Points at `stored_files`, or says why an attachment was not kept |

File notes are a `kind`, not a table of their own as the plan had it: they have
the same columns, wall, corrections and search as a call.

## Decisions

- **Never edited, never deleted.** An entry is evidence of what a client was
  told. A typed one is corrected by a new entry naming it, once; both stay. An
  imported email cannot be corrected.
- **Withdrawn when it is on the wrong matter.** Text, people and files are then
  hidden from everyone without `communications.withdraw`, and from search. Who,
  when and why stay visible. Refused under a legal hold.
- **An attachment saved as a document is a record of its own.** Withdrawing the
  entry leaves the document, which cannot be deleted either; the screen says so.
  One cannot be made from an entry already withdrawn.
- **The original email is kept byte for byte**, scanned and stored by the rules
  of [documents](documents.md). Accepted attachments are stored beside it. One of
  another type, an inline picture or an attached email is named, with the reason.
  If anything fails the malware scan nothing is kept.
- **HTML is never stored for display or shown.** It is turned into text, so no
  sender's markup reaches the browser.
- **The same email once per matter**, by its Message-ID, or by the file's hash
  when it has none. Checked again inside the transaction, with a unique key
  behind it. Withdrawing frees it. Another matter may hold it too.
- **Direction is worked out** from the sender: an address of one of the firm's
  users or staff means outgoing. The API takes a `direction` that overrides it.
- **Contacts are matched only among the matter's own people**, so saving an email
  cannot reveal that an address belongs to someone else the firm knows.
- **The matter's timeline says only that a call was recorded or an email saved**,
  never what about. The change log leaves out the text.
- **Open on a closed matter.** A client who rings a year later is part of the
  history.

## Reading email files

`EmlReader` reads internet mail (RFC 5322 and MIME) and `MsgReader` reads
Outlook's `.msg` ([MS-CFB] and [MS-OXMSG]); both answer the same struct, and
`EmailText` holds what they share. No library was added. ColdFusion's own
`cfmail` tags read a mailbox, not a file.

Files come from strangers, so each reader has limits on depth, parts, headers
and total bytes, patterns whose time grows with the length and not its square,
and answers 422 for a damaged file. `tests/resources/email/make_msg.py` makes the
Outlook sample from the published format. **A file saved by a real Outlook has
not been tried.**

Not read: signed or encrypted messages (saved, but their text is inside an
attachment), RTF-only Outlook messages (saved with no text), and Outlook items
that are not emails.

## Endpoints

| Method and path | Permission | |
| --- | --- | --- |
| `GET /communications?matterId=&kind=&q=&page=` | `communications.view` | Newest first, with an excerpt |
| `GET /communications/:id` | `communications.view` | In full |
| `POST /communications` | `communications.manage` | A typed entry, or a correction (`correctsId`) |
| `POST /communications/:id/attach` | `communications.manage` | Multipart `file` |
| `POST /communications/:id/withdraw` | `communications.manage` | `{ reason }`. Another person's entry needs `communications.withdraw` |
| `POST /communication-emails` | `communications.manage` | Multipart `file`, `matterId`, `direction?` |
| `GET /communication-files/:id` | `communications.view` | The bytes, always as an attachment |
| `POST /communication-files/:id/document` | `documents.manage` and `communications.view` | Save as a document |

Everything answers 404 for another firm's entry or one behind a wall.

## Permissions

`communications.view` and `communications.manage` go to the owner and staff
roles; `communications.withdraw` to the owner only. Roles a firm made itself
need them added.

## Tests

- `tests/specs/integration/communications/CommunicationsApiSpec.cfc`
- `tests/specs/unit/communications/EmailReadersSpec.cfc`
- `web/src/modules/communications/__tests__/api.spec.ts`

## Not built yet

- A live Outlook or Gmail connection, and sending email.
- Threads (`communication_threads` in the plan), letters and text messages.
- A contact's history across matters, and time recorded from a call.
