# Firm, staff and access

Who works at the firm, who can sign in, and what each person may do.

**A user is not the same as a staff member.** A *user* can sign in. A *staff
member* is someone work is recorded against. Most people are both: add them in
both places and link the two with the **Login** field on the staff record.
Likewise a **job title** is only what someone is called; their **role** decides
what they can do.

## Screens

| Screen | What it shows |
| --- | --- |
| Settings › Firm details | The firm's name, time zone and language setting, the web addresses it is reached on, the sign-in rules, data exports and whether the virus scanner is working |
| Settings › Offices & teams | Lists of offices, departments and job titles |
| Settings › Staff | Everyone who works at the firm, with their offices and practising certificates |
| Settings › Import data | [Bringing in your existing records](importing-your-data.md) |
| Settings › Users | Everyone who can sign in, with their roles |
| Settings › Roles | Each role, how many permissions it has and how many users hold it |
| Settings › Change log | [Who changed what](#see-who-changed-what), and when |

## Change the firm's details

1. Open Settings › Firm details.
2. Change **Name**, **Timezone** or **Locale** and choose **Save**.

The **Identifier** and the **Domains** (web addresses) are shown but cannot be
changed here.

## Add offices, departments and job titles

1. Open Settings › Offices & teams.
2. Choose **New office**, **New department** or **New job title**.
3. Fill in the **Name** and any other details, then choose **Create**.

To stop using one, edit it and turn **Active** off. It stays on the people who
already have it but cannot be given to anyone new. One that is in use cannot be
deleted.

## Add a staff member

1. Open Settings › Staff and choose **New staff member**.
2. Enter **First name** and **Last name**.
3. Choose their **Job title**, **Offices** and **Departments**.
4. In **Login**, choose their user account if they have one. Each login can
   belong to one staff member.
5. Turn on **Fee earner** if it applies, and choose **Create**.

**When someone leaves:** edit their staff record, set **Ended**, and set
**Status** to Inactive. Then [deactivate their login](#stop-someone-signing-in).
Their past work stays under their name.

## Record a practising certificate

1. Open Settings › Staff and edit the person.
2. Under **Practising certificates**, choose **Add**.
3. Enter the jurisdiction, the category as shown on the certificate, the
   number, **Valid from** and **Valid to**, and any conditions. Choose **Save**.

Add a new certificate at each renewal; do not change the old one.

The person, and everyone who can update staff, is reminded 60, 30 and 7 days
before a certificate ends and again once it has expired, by
[email](getting-started.md#reminder-emails) and on the dashboard. Reminders stop
when a later certificate for the same jurisdiction is added, or when the person
is made inactive. These days are the software's choice: your regulator's renewal
date may be earlier.

## Give someone a login

1. Open Settings › Users and choose **New user**.
2. Enter their **Name**, **Email** and a **Password** of at least 12
   characters.
3. Choose one or more **Roles**. With no role they can sign in but see almost
   nothing.
4. Choose **Create**, and tell them the password yourself. The software does
   not send emails.
5. [Link the login to their staff record](#add-a-staff-member).

## Reset a password

1. Open Settings › Users and edit the person.
2. Type a new one in **New password (optional)** and choose **Save**.

Anyone can [change their own password](getting-started.md#change-your-password)
or [use "Forgot password?"](getting-started.md#forgot-your-password).

## Reset two-step sign-in

For someone who has lost their phone and their recovery codes.

1. Open Settings › Users. The **Two-step** column shows who has it on.
2. Choose the shield beside the person, then **Reset**.

They can then sign in with their password alone and set two-step up again (at
once, if the firm requires it). The reset is recorded in the change log.

Only an owner can reset an owner's two-step. Anyone else who can edit users
can reset everyone else's.

## Sign-in rules: two-step and idle time

1. Open Settings › Firm details.
2. Under **Sign-in rules**, turn on **Everyone must use two-step sign-in**
   to require it.

Under the same heading, **Sign out after this many minutes without activity**
sets how long a sign-in may go unused: from 5 to 240 minutes, 30 unless you
change it. It does not apply to integration tokens.

Only someone with *Manage firm settings* (the owner, unless given to another
role) can change these. Requiring two-step signs nobody out: each person is
asked to set two-step up the next time they sign in. Integration tokens are
not affected by either rule.

## Export the firm's data

To take a full copy of everything the firm holds, for a backup of your own or
to move to another system:

1. Open Settings › Firm details.
2. Under **Export the firm's data**, choose **Make an export**.
3. Wait until its status reads **ready** (a minute or two for a large firm;
   you can leave the page and come back), then choose **Download**.

The ZIP holds every record as JSON, one file per table, every stored
document, and a README listing the tables and how many rows each has.
Passwords, sign-in secrets, two-step secrets and reset links are left out,
and so is any file that has not passed the malware scan.

Only the person who asked for an export can download it, and it is deleted
24 hours after it is ready. Each export and each download is recorded in the
change log. Only one export can be in progress at a time. Everyone who can export sees
the firm's exports and who made them, but can download only their own.
Someone an ethical wall keeps out of any matter cannot export, because the
export holds every matter. Only someone with
*Export firm data* (the owner, unless given to another role) sees this.

## Stop someone signing in

1. Open Settings › Users and edit the person.
2. Set **Status** to Inactive and choose **Save**. Their access ends at once.

You cannot deactivate yourself, and the firm must always keep one active owner.
Users are deactivated, not deleted.

## Create or change a role

1. Open Settings › Roles.
2. Choose **New role**, or edit an existing one.
3. Enter a **Name** and tick the **Permissions** it should have.
4. Choose **Create** or **Save**.

Every firm starts with two roles. **Owner** always has every permission and
cannot be changed or deleted. **Staff** has the everyday permissions marked
below. A person with several roles has the permissions of all of them.

## See who changed what

Every change anyone makes, on screen or through an integration, is recorded and
cannot be edited.

1. Open Settings › Change log. The newest change is first.
2. Narrow it by person, kind of record, what happened, or dates. Dates are in the
   firm's time zone.
3. Choose **Details** on a row to see each value before and after, and to open
   the record.

Only owners can open it, until a role is given *View the change log*. **Think
before giving that to a role:** the log shows changes to every kind of record,
bills and trust money included, even ones the role cannot otherwise open.

If an [ethical wall](matters.md) keeps you out of a matter, changes to it are
left out, along with any change that names it or that might concern it. A note
at the top says so.

Reading a record is not logged, only changing it.

## Every permission

"Staff" shows what the starting staff role has.

| Area | Permission | Lets someone | Staff |
| --- | --- | --- | :---: |
| Firm | View firm | See the firm's details, offices, departments and job titles | ✓ |
| | Update firm | Change the firm's name, time zone and locale | |
| | Manage firm structure | Change offices, departments and job titles | |
| | Manage firm settings | Change the sign-in rules | |
| | Export firm data | Download a copy of everything the firm holds | |
| | Import data | [Bring in](importing-your-data.md) existing contacts, clients and open matters, and undo that | |
| | Manage domains | Nothing yet: there is no screen for this | |
| Staff | View staff | See staff and their certificates | ✓ |
| | Create staff, Update staff | Add and change staff and certificates | |
| Users | View users | See who can sign in | ✓ |
| | Create users, Update users | Add users, change them and reset passwords | |
| | Delete users | Nothing yet: users are deactivated instead | |
| Roles | View roles | See roles and their permissions | ✓ |
| | Create roles, Update roles, Delete roles | Manage roles | |
| Change log | View the change log | See [who changed what](#see-who-changed-what), in every kind of record | |
| Setup | View setup data | See matter types, stages, fields and numbering | ✓ |
| | Manage setup data | Change them | |
| Contacts | View contacts, Manage contacts | See, add and change contacts | ✓ |
| | Delete contacts | Delete a contact who has never been a client | |
| | Merge duplicate contacts | Find contacts recorded twice and [merge them](contacts-and-clients.md#merge-a-duplicate) | |
| Clients | View clients, Manage clients | See clients, make a contact a client, mark one former | ✓ |
| Intake | View enquiries, Manage enquiries | Take enquiries and run conflict checks | ✓ |
| | Decide conflict checks | Record the lawyer's decision on a check | |
| Identity | View identity checks, Record identity checks | Identity checks and who may instruct | ✓ |
| Matters | View matters, Manage matters | See, open and change matters | ✓ |
| | Close matters | Close a matter after its checks, and reopen one | |
| | Manage ethical walls | Shut people out of a matter or restrict it | |
| Tasks | View tasks, Manage tasks | See, add, change and finish tasks, start workflows | ✓ |
| | Approve tasks | Approve or send back a task | |
| | Manage workflow templates | Build and publish workflows | |
| Calendar | View calendar and deadlines, Manage calendar and deadlines | Appointments and deadlines | ✓ |
| | Verify deadlines | Check a date someone else entered | |
| Court | View court proceedings, Manage court proceedings | Everything on a proceeding's page | ✓ |
| Documents | View documents, Manage documents | See, upload and generate documents | ✓ |
| | Approve documents | Approve a version someone else made | |
| | Manage templates and clauses | Write and approve templates | |
| Communications | View communications, Record communications | Read, save and record a matter's emails, calls and file notes; withdraw their own | ✓ |
| | Withdraw communications | Withdraw anyone's entry, and read withdrawn ones | |
| Billing | View billing, Manage billing | Record time and disbursements, costs records, draft invoices | ✓ |
| | Issue invoices | Issue an invoice and credit it | |
| | Record payments | Record, allocate and reverse payments | |
| | Set billing rates | Set hourly rates | |
| Reports | View money reports | Open [Unpaid bills and Time per person](reports.md) and download them | |
| Trust | View trust ledgers | See ledgers, the cash book and reconciliations | ✓ |
| | Receipt trust money | Open ledgers and record receipts | |
| | Withdraw trust money | Authorities, payments, transfers and reversals | |
| | Reconcile trust accounts | Reconciliations and statements | |
| | Keep trust accounts | Add and close accounts, close ledgers, holidays, trust settings | |
| Wills & estates | View wills and estates, Manage wills and estates | Wills, safe custody, probate and estates, including the estate's money | ✓ |
| | Approve wills and estates | Approve wills and distribution plans, check beneficiaries, hand over assets, reverse entries | |
| AI | Manage AI providers | Add AI services and their keys, test them, switch them on and off ([AI providers](ai-providers.md)) | |
