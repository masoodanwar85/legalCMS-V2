# Documents and templates

Documents belong to a matter. Every version is kept and can never be changed.
Templates let the firm produce standard documents with the matter's details
filled in.

**Permissions:** View documents, Manage documents. Approving needs **Approve
documents**; writing templates needs **Manage templates and clauses**.

## Screens

| Screen | What it shows |
| --- | --- |
| Matter page › Documents card | The matter's documents, with the latest and approved versions |
| A document's page | Every version, its files, who made it, and approval |
| Settings › Document templates | The firm's templates and clauses |
| A template's page | Its text, the fields it can use, and its versions |

There is no list of all documents, and no search inside them. Go through the
matter.

## Upload a document

1. On the matter, under **Documents**, choose **Upload**.
2. Choose the **File**, give it a **Title** and **Kind**, and choose **Upload**.

Accepted: PDF, Word (.docx), Excel (.xlsx), PowerPoint (.pptx), PNG, JPG, text
and CSV, normally up to 25 MB. Older Office files (.doc, .xls), files with
macros and zip files are refused. Save an old file as .docx first.

Files are checked for viruses if the administrator has set up a scanner. If a
file will not download, it has not passed that check. An administrator can see
whether the scanner is working under **Malware scanner** on Settings › Firm
details.

A file stored while the scanner was not set up or not answering shows **Not
scanned** or **Scan failed**. Once the scanner works again, choose **Scan
again** beside the file (you need to be able to manage documents). If it
passes, it can be downloaded. A file that **failed the malware scan** is
never scanned again.

An administrator can scan every waiting file at once: on Settings › Firm details,
under **Malware scanner**, choose **Scan waiting files**. The card shows how
many files are waiting, and the result says how many passed, how many were
infected and how many still could not be scanned.

## Add a new version

1. Open the document. Under **Versions**, choose the file and say what changed.
2. Choose **Upload new version**.

To go back to an older version, choose **Restore** beside it. This makes a new
version with the old content; nothing is lost.

## Approve a version

1. Download and read the version.
2. Choose **Approve** beside it, add a note if useful, and confirm.

Approval covers that exact version only. A later version must be approved
again. You cannot approve a version you made. The long code shown (SHA-256) is a
fingerprint of the file: the same code means exactly the same file.

## Archive a document

Set **Status** to Archived and choose **Save**. Documents cannot be deleted, and
an archived one takes no new versions.

## Generate a document from a template

1. On the matter, under **Documents**, choose **Generate from template**.
2. Choose the **Template**. Only approved ones are offered. One that uses a
   will's answers is offered [on the will's page](wills-and-estates.md#generate-the-will-document)
   instead.
3. Fill in any extra boxes the template asks for, such as the executor's name.
4. Choose **Generate**.

You get a Word file and a PDF as a new document. To change it, download the Word
file, edit it, and upload it as a new version. **Always read a generated
document before it is used.**

**Generate again** on a version repeats it with the same text and details it
used the first time, even if the template has changed since.

## Write a template

1. Open Settings › Document templates and choose **New template**.
2. Enter the **Name** and the **Text**, and choose **Create**.
3. On the template's page, edit the text and choose **Save draft**.
4. Choose **Approve draft**. It can now be used.

To change an approved template, edit the text and choose **Start a new draft**.
The approved text stays in use until you approve the new one. To retire a
template, turn **In use** off.

### What you can put in a template

The page lists every field under **Fields you can use**.

| To do this | Write |
| --- | --- |
| Fill in a detail | `{{matter.title}}`, `{{client.name}}`, `{{today.long}}` |
| Ask for something when generating | `{{input.executorName}}` |
| Show words only in some cases | `{{#if clients.many}}We act for both of you.{{#else}}We act for you.{{/if}}` |
| Repeat for each client | `{{#each clients}}{{item.name}}{{/each}}` |
| Include a clause | `{{clause:revocation}}` |
| Use a will's answers | `{{will.executorNames}}`: see [Write a will template](wills-and-estates.md#write-a-will-template) |
| Make a heading | Start the line with `# ` or `## ` |

Example:

```
# Costs update
{{today.long}}

Dear {{client.name}}

{{matter.title}} (our reference {{matter.number}})

{{input.message}}
```

Only text and headings are supported: no bold, tables or numbering. Finish the
formatting in Word.

## Write a clause

A clause is wording shared by several templates. Choose **New clause**, give it
a **Name**, a short key such as `revocation`, and its **Text**, then approve it
the same way. The key cannot be changed later. A template that uses a clause
cannot be approved until the clause is.

## Not available yet

- Searching inside documents, editing them in the browser, or electronic
  signing.
- A record of who downloaded a file.
- Linking a document to a filing, a costs agreement or a trust authority on
  screen.
