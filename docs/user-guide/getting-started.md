# Getting started

## Sign in

1. Open your firm's own web address. Each firm has its own; there is no shared
   sign-in page.
2. Enter your **Email** and **Password** and choose **Sign in**.

You stay signed in for up to 12 hours, or until you close the browser tab. To
leave sooner, choose **Sign out** at the top right.

If sign-in is refused, the message is the same whether the email, the password
or the account is the problem. This is on purpose. There is no "forgot
password" link yet: ask someone who manages users to
[reset it for you](firm-staff-and-access.md#reset-a-password).

## The menu

| Menu | Pages |
| --- | --- |
| **Dashboard** | A welcome page, with the number of users and roles |
| **Clients** | Enquiries, Contacts, Clients |
| **Matters** | Matters, Tasks |
| **Wills & estates** | Wills, Safe custody, Estates |
| **Calendar** | Calendar, Deadlines |
| **Billing** | My time, Invoices, Payments |
| **Trust** | Ledgers, Cash book, Reconciliations |
| **Firm** | Firm details, Offices & teams, Staff |
| **Access** | Users, Roles |
| **Setup** | Matter types, Stages & fields, Numbering, Document templates, Billing rates, Trust accounts, Workflows |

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
- **Every change is logged**, with who made it and when. There is no screen
  for viewing that log yet.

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
   client number if you are moving from another system.
8. **[Billing rates](billing.md#set-an-hourly-rate)** for each fee earner.
9. **[Document templates](documents-and-templates.md#write-a-template)** and
   **[workflows](tasks-and-workflows.md#build-a-workflow)**.
10. **[Trust accounts and public holidays](trust.md#set-up-a-trust-account).**
    Read the [warning about real trust money](trust.md) first.
