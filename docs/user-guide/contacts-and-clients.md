# Contacts and clients

A **contact** is any person or organisation the firm deals with: clients, other
parties, barristers, agents. A **client** is a contact the firm acts for. Every
client is a contact, but not every contact is a client.

Joint clients, such as spouses, are always two separate contacts, linked by a
relationship.

**Permissions:** View contacts, Manage contacts, View clients, Manage clients,
and View or Record identity checks. Deleting needs **Delete contacts**,
and merging needs **Merge duplicate contacts**.

## Screens

| Screen | What it shows |
| --- | --- |
| Clients › Contacts | Everyone, searchable by name, former name, email or phone |
| Clients › Contacts › Find duplicates | Contacts that may have been recorded twice |
| Clients › Clients | Only clients, searchable by name or client number |
| A contact's page | Details, addresses, email and phone, other names, client status, relationships and identity checks, as plain text. **Edit** opens the form |

## Add a contact

Search first, to avoid a duplicate ([merge one](#merge-a-duplicate) if it happens). To
add many at once, [import them](importing-your-data.md).

1. Open Clients › Contacts and choose **New contact**.
2. Choose **Person** or **Organisation**. This cannot be changed later.
3. Fill in the details. An ABN or ACN is checked and refused if it is not a
   valid number.
4. Add addresses, emails and phones, marking one of each as **Primary**.
5. Under **Also known as (one per line)**, add any other names. The conflict
   check searches them.
6. Choose **Create**.

## Change a contact's name

Open the contact and choose **Edit**. Change the name and choose **Save**. The old name is kept and shown as "Formerly",
and searches and conflict checks still find it.

## Make a contact a client

People who come through an [enquiry](enquiries-and-conflicts.md) become clients
automatically, after the conflict check. To do it by hand:

1. Open the contact.
2. On the **Client** card, choose **Make client**.
3. Leave the client number blank to use the next one, or type your own, and choose
   **Make client** again.

> Doing this by hand skips the conflict check. A matter can still only be
> opened from a cleared enquiry.

A client number is given once and cannot be changed.

## Mark a client as former

Open the contact and choose **Mark former client**. They stay on file so a
conflict check still finds them. Choose **Act for them again** to undo it.

## Record a relationship

1. On the contact, choose **Add relationship**, then what this contact is, such as
   Director or Spouse.
2. Search for the other contact and choose **Add**.

Read it as a sentence: "Jane Citizen *is* director *of* Citizen Pty Ltd".

## Record an identity check

1. Open the contact and find the **Identity** card.
2. Choose **Record identity check**.
3. Enter the date, how it was done, the outcome and the **Standard followed**.
4. If a document was seen, choose its type and enter the issuer, number and
   expiry. **Only the last four characters of the number are kept.**
5. Set **Review by** if your firm wants to check again later. Whoever did the
   check is reminded 30 and 7 days before, and on the day, by
   [email](getting-started.md#reminder-emails) and on the dashboard.
6. Choose **Record**.

Recording a newer check of the same contact stops the old one's reminders. If the
person who did it can no longer sign in, the firm's owners are reminded instead.

A check cannot be edited or deleted. If you made a mistake, record a new one.
The software records what was done; it does not say whether a check is required
or is enough.

## Record who may instruct for an organisation

On the organisation, beside **Who may instruct**, choose **Add**. Find the person, choose their
authority (such as Director), note the evidence, and choose **Add**. The
person's own page shows the same under **May instruct for**.

## Archive or delete a contact

- **Archive:** choose **Edit**, set **Status** to archived and choose **Save**. The contact drops
  out of the normal list but stays on file.
- **Delete:** only for a contact who has never been a client. Choose **Delete**.
  Someone named on a matter under a [legal hold](matters.md#place-a-legal-hold)
  cannot be deleted.

## Merge a duplicate

For one person or organisation recorded twice, which often shows up after an
[import](importing-your-data.md). **A merge cannot be undone.**

1. Open Clients › Contacts and choose **Find duplicates**. It lists contacts with
   the same name, former name, alias, ABN or ACN.
2. Choose **Compare** on a pair. To merge two that are not listed, open the one to
   keep, choose **Merge a duplicate** and search for the other.
3. Check the **Afterwards** column. Choose **Swap** to keep the other one instead.
4. Choose **Merge**, then confirm.

What happens:

- The kept contact's own answers win. The other's fill only what was blank.
- Addresses, emails, phones and notes from both are kept.
- Every name the other went by becomes an **Also known as** name, so a conflict
  check still finds it.
- Matters, enquiries, documents, relationships, identity checks and court
  proceedings move to the kept contact, and the other is deleted.
- If both were clients, the kept one's client number stays. Searching Clients
  for the old number still finds them, and no new client can be given it.
- The contact's page says what was merged into it, by whom and when. The
  [change log](firm-staff-and-access.md#see-who-changed-what) has everything both
  contacts said before.

It is refused, with the reason, when:

- their dates of birth or death, ABNs or ACNs differ, or they are recorded as
  related to each other. If that is a mistake, correct it first;
- the one to be deleted has issued bills, payments or trust money under its own
  client number, because those cannot be changed. Keep that one instead. If both
  have them, they cannot be merged;
- both are named on the same matter, engagement or court proceeding. Take one
  off first;
- both have the same relationship or authority with the same contact, but with
  different details. Remove the wrong one first;
- the one to be deleted is on a matter under a
  [legal hold](matters.md#place-a-legal-hold).

**Two people can share a name.** Give each their date of birth, or record how they
are related, and the pair leaves the list. Never merge spouses, or a parent and
child of the same name.
