# Setting up a server

What a server needs beyond `box install` and `box migrate up` (see the
[README](../README.md)). Every setting here goes in `.env` beside `box.json`,
and every one is listed, empty, in `.env.example`. Restart the server after
changing `.env`: CommandBox reads it at start-up.

## Two-step sign-in

`TWO_STEP_ENCRYPTION_KEY` encrypts each person's authenticator secret. Make one
per server and keep it with the server's other secrets, not in the database
backup:

```bash
openssl rand -base64 32
```

Without it nobody can turn two-step sign-in on, and a firm that requires
two-step cannot sign anyone in who has not set it up. Do not change it once
people use two-step: their secrets can no longer be read, and an administrator
has to reset two-step for each of them.

## Outgoing mail

"Forgot password?" sends a link by email. Set an SMTP account the server can
send through (the firm's own mail service, or a transactional service):

| Setting | Example | |
| --- | --- | --- |
| `SMTP_HOST` | `smtp.example.com` | Empty: nothing is sent |
| `SMTP_PORT` | `587` | |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | | |
| `SMTP_TLS` | `true` | STARTTLS, usual on 587 |
| `SMTP_SSL` | `false` | `true` for TLS from the start, usual on 465 |
| `MAIL_FROM` | `LegalCMS <no-reply@example.com>` | Must be an address the SMTP account may send as |
| `MAIL_LINK_SCHEME` | `https` | Links use the firm's own address the request came in on |

ColdFusion needs its `mail` package: `box install` adds it on a new server
(`cfpm install mail`); on an existing one run `box cfpm install mail` and
restart.

Without `SMTP_HOST`, a development server (`ENVIRONMENT=development`) writes the
message, link included, to `app/logs/app.log` instead of sending it. Any other
environment sends nothing and logs an error; the person sees the usual answer
and gets no email.
