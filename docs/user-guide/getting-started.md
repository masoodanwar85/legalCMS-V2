# Getting started

## Sign in

1. Open your firm's own web address. Each firm has its own; there is no shared
   sign-in page.
2. Enter your **Email** and **Password** and choose **Sign in**.
3. If you use two-step sign-in, type the 6-digit code your authenticator app
   shows. Lost your phone? Choose **Use a recovery code** and type one of the
   codes you saved. Each works once. After ten wrong codes you must wait
   half an hour before trying again.

You stay signed in for up to 12 hours, or until you close the browser tab. To
leave sooner, choose **Sign out** at the bottom of the menu.

If nothing happens for a while (30 minutes, unless your firm chose otherwise),
you are signed out. A minute before, a message asks **Still there?**: choose
**Stay signed in** to carry on. Working in any open tab of the app counts, and
being signed out this way signs out every tab.

If your firm requires two-step sign-in and you have not set it up, you are
asked to straight after your password (see
[Two-step sign-in](#two-step-sign-in)). You cannot go further until you do.

If sign-in is refused, the message is the same whether the email, the password
or the account is the problem. This is on purpose.

## Forgot your password

1. On the sign-in page choose **Forgot password?** and enter your email.
2. Open the link in the email within an hour, and choose a new password of at
   least 12 characters.

The page says the same thing whether or not the email belongs to anyone, so it
cannot be used to find out who works at the firm. A link works once, and
asking again makes the older links stop working. Setting a new password this
way signs you out everywhere. Two-step sign-in stays on. No email? Someone who
manages users can [reset it for you](firm-staff-and-access.md#reset-a-password).

## Change your password

Choose your name at the bottom of the menu, then under **Change password** enter
your current password and the new one twice. You stay signed in here, and are
signed out everywhere else.

## Reminder emails

When a reminder comes due on a task assigned to you, or on a deadline you are
responsible for, you get an email that morning (from 7 am in your firm's time
zone) listing everything that came due. Each reminder is emailed once. If a
task gets a new reminder date, or a deadline moves, you are reminded again.

You are also emailed before a
[practising certificate](firm-staff-and-access.md#record-a-practising-certificate)
of yours ends, and before an
[identity check](contacts-and-clients.md#record-an-identity-check) you did is due
for review.

To stop them, choose your name at the bottom of the menu and turn off **Email me
my reminders**. Reminders still show in Tasks and Deadlines and on the
dashboard. If the card says the server cannot send email, reminders show on
screen only until an administrator sets that up.

## Two-step sign-in

With two-step sign-in, someone who learns your password still cannot sign in
without your phone.

1. Choose your name at the bottom of the menu to open **Your account**.
2. Under **Two-step sign-in**, choose **Set up two-step sign-in**.
3. Scan the QR code with an authenticator app (Google Authenticator, Microsoft
   Authenticator, 1Password and others), or type the key it shows.
4. Type the 6-digit code the app shows. Two-step is on only once that code is
   accepted.
5. Save the ten **recovery codes** somewhere safe. They are shown once. Each
   signs you in once if you lose your phone.

To turn it off, choose **Turn off** and type your password. You cannot turn it
off while your firm requires it. If you lose your phone and your recovery
codes, someone who manages users can
[reset your two-step sign-in](firm-staff-and-access.md#reset-two-step-sign-in).

## The dashboard

The first page after you sign in. Each box shows only if your role allows it,
and leaves out matters you are walled off from. Choose a row to open it, or the
link under a box for the full list.

| Box | What it shows | Permission |
| --- | --- | --- |
| **My deadlines** | Open deadlines you are responsible for, the oldest first, so overdue ones lead | `calendar.view` |
| **My hearings, next 4 weeks** | Listed hearings where you are the person appearing | `calendar.view` and `proceedings.view` |
| **My tasks** | Open tasks assigned to you, by due date | `tasks.view` |
| **Nobody assigned** | On matters you are the responsible lawyer for (and for an owner, also matters with no responsible lawyer who can sign in): open deadlines with nobody responsible, and hearings in the next 3 months with nobody appearing. Someone marked inactive counts as nobody | `calendar.view`; hearings also need `proceedings.view` |
| **Renewals and reviews** | Practising certificates about to end or already expired, and identity checks due for review: the ones you are reminded about by email | `staff.view` or `identity.view` |
| **Unpaid bills** | What clients owe on issued invoices, and how much is past its due date | `billing.view` |
| **Held in trust** | What the trust ledgers hold, for each account when there are several, and a warning if a ledger is in debit | `trust.view` |

**Give every matter a responsible lawyer.** Without one, its unassigned deadlines
and hearings show only to the firm's owners. Your login must also be linked to
your [staff record](firm-staff-and-access.md), because work is assigned to staff.

**Held in trust** counts only the matters you can see, so it can be less than
the bank balance. Use Trust › Reconciliations to check the bank.

## The menu

The menu is down the left. Choose a heading to see its pages. On a phone or a
narrow window, open it with the button at the top left.

| Menu | Pages |
| --- | --- |
| **Dashboard** | [Your own work and the firm's money](#the-dashboard) |
| **Clients** | Enquiries, Contacts, Clients |
| **Matters** | Matters, Tasks, Closed files |
| **Wills & estates** | Wills, Safe custody, Estates |
| **Calendar** | Calendar, Deadlines |
| **Billing** | My time, Invoices, Payments |
| **Trust** | Ledgers, Cash book, Reconciliations |
| **Reports** | [Unpaid bills, Time per person, Matters by status](reports.md) |
| **Settings** | One page listing everything for setting the firm up, in three groups (below) |
| Your name | [Your account](#two-step-sign-in): password, two-step sign-in, reminders |

The **Settings** page:

| Group | Pages |
| --- | --- |
| Firm | Firm details, Offices & teams, Staff, Import data |
| Access | Users, Roles, Change log |
| Setup | Matter types, Stages & fields, Numbering, Document templates, Billing rates, Invoice details, Trust accounts, Workflows, AI providers |

In this guide, "Settings › Numbering" means open **Settings**, then choose
**Numbering**.

**You only see what your role allows.** If a menu item or button described in
this guide is missing, you do not have the permission for it. Each page lists
the permissions it uses, and your firm's owner can
[change your role](firm-staff-and-access.md#create-or-change-a-role).

## How every screen behaves

- **Lists** show 10, 25 or 50 rows at a time. Choose a row to open it. Most
  lists start filtered to current records, so choose "All" to see older ones.
- **Saving.** Change the fields, then choose **Save**. Nothing is saved until
  you do. Some small actions, such as adding a party or a team member, save
  straight away.
- **Errors** appear in red beside the field that needs attention.
- **"Someone else changed this since you opened it."** Two people edited the
  same record. Reload the page and make your change again. This stops one
  person silently overwriting the other.
- **Important records are not deleted.** Matters are closed, documents are
  archived, deadlines are vacated, payments are reversed. The history stays.
- **Some jobs need two people.** The person who did the work cannot also
  approve it. See the next section.
- **Every change is logged**, with who made it and when. Owners can
  [see that log](firm-staff-and-access.md#see-who-changed-what).

## Jobs that need a second person

| Job | Who does the second step | Permission |
| --- | --- | --- |
| Verify a legal deadline | Anyone except the person who set the date | Verify deadlines |
| Verify what a court order requires | Anyone except the person who recorded it | Verify deadlines |
| Approve a task that needs approval | Anyone except the person who marked it done | Approve tasks |
| Approve a document version | Anyone except the person who made it | Approve documents |
| Authorise a payment out of trust | Anyone except the person who prepared it, unless the firm has [turned this off](trust.md#sole-practitioners) | Withdraw trust money |
| Review a trust reconciliation | Anyone except the person who prepared it | Reconcile trust accounts |

A new firm starts with one user, so these steps stay waiting until a second
user with the permission is added.

## Set up a new firm

Firms themselves are created by the LegalCMS administrator; there is no
sign-up page. Once you can sign in as the firm's owner, work through this list.
Steps 1 to 5 are needed before real work; the rest can wait until you use that
part.

1. **[Firm details](firm-staff-and-access.md#change-the-firms-details)**:
   check the name and time zone.
2. **[Offices, departments and job titles](firm-staff-and-access.md#add-offices-departments-and-job-titles).**
3. **[Roles](firm-staff-and-access.md#create-or-change-a-role)**: decide who
   may do what. Create one for solicitors and one for accounts, for example.
4. **[Users](firm-staff-and-access.md#give-someone-a-login)**: give each
   person a login and a role.
5. **[Staff](firm-staff-and-access.md#add-a-staff-member)**: add each person
   and link them to their login in the **Login** field. Without this link a
   person cannot record time, and "my tasks" is empty for them.
6. **[Matter types](setup.md#add-practice-areas-and-matter-types)**, then
   **[stages and custom fields](setup.md#add-stages)**.
7. **[Numbering](setup.md#change-how-numbers-look)**: set the next matter and
   client number if you are moving from another system and not importing.
8. **[Import your data](importing-your-data.md)**: your existing contacts,
   clients and open matters, from an Excel file.
9. **[Billing rates](billing.md#set-an-hourly-rate)** for each fee earner.
10. **[Document templates](documents-and-templates.md#write-a-template)** and
   **[workflows](tasks-and-workflows.md#build-a-workflow)**.
11. **[Trust accounts and public holidays](trust.md#set-up-a-trust-account).**
    Read the [warning about real trust money](trust.md) first.
