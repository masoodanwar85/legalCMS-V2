# LegalCMS

A multi-tenant legal practice management system. Each law firm manages its own
clients, matters, documents, calendar and billing from one shared platform.

- **API:** ColdBox 8 on Adobe ColdFusion 2025, MySQL 8, versioned REST at `/api/v1`
- **Front end:** Vue 3 + Vite + TypeScript + PrimeVue, in [`web/`](web/)

## Running locally

```bash
# Uses your local MySQL 8 on 3306. Create the database once:
mysql -u root -p -e "CREATE DATABASE legalCMS_V2 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"

box install                                         # then set DB_USER / DB_PASSWORD in .env
box migrate up
box server start                                    # API on http://127.0.0.1:8600

cd web
npm install
npm run dev                                         # UI on http://demo.localhost:5173
```

Open http://demo.localhost:5173 and sign in as `owner@demo.localhost` /
`demo-password-123` (created by the demo seed). Each firm is its own host;
plain `localhost` is no firm.

### Sample data

To see every screen with something on it, fill the two demo firms with made-up
records. On your own machine only; it takes about half a minute and is safe to
run twice (nothing is made twice, and nothing already there is changed):

```bash
cp resources/database/seeds/DemoFirms.cfm public/__demofirms.cfm   # the firms and their owners
cp resources/database/seeds/DemoData.cfm public/__demodata.cfm     # everything else
curl http://127.0.0.1:8600/__demofirms.cfm
curl http://127.0.0.1:8600/__demodata.cfm
rm public/__demofirms.cfm public/__demodata.cfm
```

Everyone signs in at http://demo.localhost:5173 with `demo-password-123`:

| Sign in as | Who | Can do |
| --- | --- | --- |
| `owner@demo.localhost` | Robin Ashgrove, owner | Everything |
| `principal@demo.localhost` | Priya Raman, principal | Everything except what only an owner may do; gives second approvals |
| `solicitor@demo.localhost` | Daniel Okafor, senior solicitor | Runs matters; sees trust money but cannot move it |
| `mei.tanaka@demo.localhost` | Mei Tanaka, solicitor | The same |
| `paralegal@demo.localhost` | Sofia Marino, paralegal | Helps on matters; cannot approve |
| `accounts@demo.localhost` | Graham Whitlow, accounts | Bills, payments and the trust account; no wills or estates |
| `reception@demo.localhost` | Hannah Leeds, reception | Enquiries, contacts and the diary |

`twostep@demo.localhost` shows how a person with two-step sign-in looks in the
user list. Nobody can sign in as them. The second firm has a few records of its
own: `owner@second.localhost` at http://second.localhost:5173.

For a pilot or production server (two-step key, mail, virus scanner) see
[docs/setup.md](docs/setup.md).

## Where to look

| | |
| --- | --- |
| [docs/user-guide/](docs/user-guide/README.md) | How to use the software: every screen and common task, for anyone in a firm |
| [docs/FEATURES.md](docs/FEATURES.md) | What is built, what is not, and the changelog |
| [AGENTS.md](AGENTS.md) | Rules, commands and CFML traps for anyone changing the code |
| [docs/architecture/overview.md](docs/architecture/overview.md) | Stack, tenancy, auth and module decisions, and the delivery groups |
| [docs/architecture/admin-screens.md](docs/architecture/admin-screens.md) | Sign-in, the admin screens and the endpoints behind them |
