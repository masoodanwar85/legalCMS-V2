# Wills and estates

Prepare wills, keep track of the originals you hold, and look after the estate
of someone who has died.

> The software records what you decide and checks the sums. It does not know
> whether a will is valid, who inherits when there is no will, or how long you
> must wait before paying anyone. Those stay with the lawyer.

**Permissions:** View wills and estates, Manage wills and estates, and Approve
wills and estates. The starting staff role has the first two.

## Screens

| Screen | What it shows |
| --- | --- |
| Wills & estates › Wills | Every will and codicil, by name, matter or status |
| Wills & estates › Safe custody | Every original document held or released |
| Wills & estates › Estates | Every estate |
| Matter page › People & details › Wills and estate card | What belongs to this matter, and where you start new ones |

You see an estate only if you may see every matter linked to it.

## Prepare a will

1. Open the client's matter. On the **Wills and estate** card, choose **Prepare a
   will**.
2. Choose **Whose will** and the **Kind**, then **Start**. Two spouses need two
   wills.
3. Fill in the instructions, then add the executors and other appointments, the
   gifts, and who shares what is left. For a person, pick a contact or just type
   a name.
4. Give each share as a fraction, such as 1 of 3. Together they must make exactly
   one whole.
5. If a gift depends on something, say so in **Only if**, and say what happens
   otherwise in **If not, then**.
6. Choose **Save**.

Messages at the top list what must be fixed before the will can be approved.

## Approve and sign a will

1. Someone with the approving permission opens the will and chooses **Approve**.
   If it has no executor, or nobody is named for what is left, they must say why
   in the note.
2. To change an approved will, choose **Back to draft**. It then needs approving
   again.
3. After the client has signed, choose **Record signing** and enter the date,
   place and witnesses.
4. Upload the signed will to the matter's **Documents**, then choose **Link the
   signed copy** and pick it. The version you link stays linked, even if a new
   version is uploaded later. During a legal hold the link cannot be changed.
5. When a will no longer counts, choose **Retire** and say why. Signing a new will
   does not retire the old one for you.

## Generate the will document

You need one approved template that uses the will's answers. The software comes
with no will wording: see [Write a will template](#write-a-will-template).

1. Save the will, then choose **Generate document**.
2. Choose the **Template**. Only templates that use a will's answers are listed.
3. If you generated this will before, choose under **Make** whether to add a new
   version of that document or start a new one.
4. Fill in anything else the template asks for, and choose **Generate**.

You get a Word file and a PDF on the matter, under **Documents**. **Read it
against the instructions before anyone signs it.** If you change the will
afterwards, generate it again: the document does not update itself.

You can generate from a draft or an approved will, not from a signed or retired
one. You need the **Manage documents** permission. Anyone who can see the
matter's documents can open the result.

## Write a will template

Write it like [any other template](documents-and-templates.md#write-a-template),
using these as well. The template's page lists every one.

| To put in | Write |
| --- | --- |
| The person's name | `{{will.name}}` |
| The executors, as "A, B and C" | `{{will.executorNames}}` |
| Words only when there are several | `executor{{#if will.manyExecutors}}s{{/if}}` |
| Words only when a guardian is named | `{{#if will.guardianNames}}...{{/if}}` |
| A mark on an unapproved will | `{{#if will.draft}}DRAFT{{/if}}` |

Gifts and shares repeat, one for each:

```
{{#each will.gifts}}
({{item.position}}) To {{item.recipient}}: {{item.description}}{{#if item.amount}} (${{item.amount}}){{/if}}
{{#if item.condition}}
Only if {{item.condition}}. If not, {{item.ifFails}}.
{{/if}}
{{/each}}

{{#each will.residue}}
{{item.share}} to {{item.recipient}}
{{/each}}
```

**Include the conditions.** Nothing warns you if a template leaves out an answer.
Background notes cannot be put into a document. Wishes typed as several
paragraphs come out as one.

## Keep an original in safe custody

1. On the matter's **Wills and estate** card, choose **Take into safe custody**.
2. Say what it is, whose it is, where it is kept, and when and from whom you
   received it.

To find one later, search Wills & estates › Safe custody by owner, packet number
or place.

### Release an original

Choose **Release** beside it. Enter who took it and on whose authority. This
cannot be undone, and is refused while the matter is on a
[legal hold](matters.md#place-a-legal-hold). You can release a document after its
matter has closed.

## Start an estate

1. On the matter's **Wills and estate** card, choose **Start an estate**.
2. Enter who died and when. They need not be a client, and you can say the will is
   not known yet.
3. If other matters work on the same estate, such as the sale of the house, choose
   **Link another matter** on the estate's page.

## Follow a probate application

All on the estate's **Probate** card:

1. Choose **New application** and fill in the court, the applicants and any notice
   published.
2. When it has been filed, choose **Lodged**.
3. If the court raises a question, choose **Court asked something**. Choose
   **Answer** once it is dealt with. If you gave a day to respond by, choose
   **Add a deadline** to have it listed and reminded with your other
   [deadlines](calendar-and-deadlines.md). A second person checks its date.
   It follows the question: answering marks it met, and changing the day to
   respond by moves it, which needs checking again.
4. When the grant is made, choose **Record a grant**. Use this too for a grant
   someone else obtained. If it was refused or withdrawn, choose **Refused or
   withdrawn**.

## Record assets and debts

- **Add an asset**, then **Value** to record what it is worth, as at which day and
  who says so. Values are added, never changed.
- Clear **Part of the estate** for something that passes another way, such as a
  joint bank account. It stays listed but is never counted.
- **Add a debt** for each debt or claim. Until it is paid or rejected, it holds
  money back from the beneficiaries.

> **Pending a lawyer's review.** Anyone who can work on the estate can mark a
> debt rejected, and no one has to approve that. Rejecting a debt frees the
> money it held back for the beneficiaries. Until a lawyer confirms this is
> right, have a second person check before you reject a debt.

## Record the estate's money

The **Estate account** covers all the estate's money, wherever it is held.

> It is not the firm's trust account. Money held in trust must also be receipted
> and paid on the [trust ledger](trust.md).

| What happened | Where |
| --- | --- |
| An asset was sold, or a bank account closed | **Sold or collected**, beside the asset |
| Rent, interest or a dividend came in | **Income** |
| The funeral, a valuer or a fee was paid | **Expense** |
| A debt was paid | **Pay**, beside the debt |

You cannot pay out more than the estate has in hand. Entries are never edited. If
one is wrong, someone with the approving permission chooses **Reverse**, and you
enter it again.

## Pay the beneficiaries

1. **Add a beneficiary** for each person: what they are entitled to, under what,
   and where it says so.
2. Someone with the approving permission compares each one with its source and
   chooses **Check**. If the beneficiary is changed later, it must be checked
   again.
3. Choose **New plan**. Enter what to **Hold back** and what for, and an amount for
   each person to be paid. Leave the others blank.
4. Someone with the approving permission chooses **Approve**. The plan cannot pay
   more than is left after debts and the amount held back.
5. Choose **Pay** beside each person when the money goes out.

If a new debt turns up, payments stop as soon as too little is left. A new plan
replaces the old one, and whatever the old one had not paid lapses.

To give someone the asset itself, choose **Hand over** beside it. This is not held
back by debts or the plan, so check first what is still owed.

> **Pending a lawyer's review.** An asset can be handed over even while debts are
> unpaid. Until a lawyer confirms this is right, do not hand over an asset while
> the estate still owes money unless the lawyer on the matter agrees.

## Print the account for the beneficiaries

1. On the **Estate account** card, choose **Print for beneficiaries**.
2. Choose **Whose copy**. *Everyone* names each beneficiary and what they were
   given. One person's copy shows what the others were given as a single total.
3. Choose **Download**, and **read the PDF before you send it**.

It shows the account as it stands today: money received and paid, what is in
hand, debts not yet paid, money held back, each asset with its latest value, and
what the beneficiaries were given. It leaves out entries that were reversed,
rejected debts, assets that are not part of the estate, and your notes.

- Descriptions print as they were typed. If one names another beneficiary, so
  will the copy.
- Someone entitled to two things gets both in one copy only if you picked the
  same contact for each.
- The firm's name, ABN and address come from your invoice details and office.

> It is not a court form, and nobody has checked what an account must show by
> law. The lawyer decides whether it is enough.

## Close the matter

[Closing a matter](matters.md#close-a-matter) also looks for unsigned wills,
originals still held and an unfinished estate.

## Not available yet

- Filling in beneficiaries from a will.
- Printing the account as it stood on an earlier day.
- Court forms, online lodgement, tax, interest and commission.
- Selling part of an asset. Record it as two assets first.
