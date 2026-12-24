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

## AI providers

Each firm adds its own AI services (OpenAI, Claude, Gemini and others) and
their API keys under **Setup → AI providers**. `AI_KEY_ENCRYPTION_KEY` seals
those keys in the database. Make one the same way, and keep it apart from the
database backup:

```bash
openssl rand -base64 32
```

Without it no firm can save a key. Do not change it once keys are saved: every
firm would have to enter its keys again.

`AI_TIMEOUT_SECONDS` (default 60) is how long to wait for one provider before
trying the firm's next one.

The server calls the providers itself, so its firewall must let it reach them
over https: `api.openai.com`, `api.anthropic.com`,
`generativelanguage.googleapis.com`, `api.mistral.ai`, `api.deepseek.com`,
`api.x.ai`, `api.groq.com`, and the address of any "Other (OpenAI-compatible)"
service a firm adds. On a live server that address must be https and public;
an address inside your own network is refused.

## Behind a proxy or load balancer

LegalCMS limits "Forgot password?" requests by the visitor's IP address. When
a load balancer, Cloudflare or nginx sits in front of the server, every request
arrives from the proxy's address, so all visitors share one limit. List the
proxies in `TRUSTED_PROXIES` and LegalCMS takes the visitor's address from the
`X-Forwarded-For` header they add:

| Setting | Example | |
| --- | --- | --- |
| `TRUSTED_PROXIES` | `10.0.0.0/8, 127.0.0.1` | Addresses or CIDR ranges (IPv4 or IPv6), comma-separated. Empty: the header is ignored |

Leave it empty until there is a proxy. List only addresses your own proxies
connect from: the header is believed for any request from a listed address, so
listing too wide a range (or a public one) lets visitors fake their address and
get around the limit. For Cloudflare, list its published ranges, and make the
server refuse connections that do not come through Cloudflare. An entry that
is not a valid address or range is ignored. A proxy that adds a port to the
address (`203.0.113.7:51234`, as Azure Application Gateway does) is not
supported yet: visitors then share the proxy's limit, as with the setting off.

With a proxy in front, a server error page never shows the debugging detail it
otherwise shows to requests from the server itself.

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

### Reminder emails

The same settings send reminder emails for tasks and deadlines. A scheduled
job runs every hour; each firm's are sent from `REMINDER_EMAIL_HOUR` (default
`7`) in the firm's own time zone, set on Firm details. Each reminder goes to
each person once, and a failed send is tried again on the next run, up to five
times. Links in them use the firm's primary address with `MAIL_LINK_SCHEME`.
Without SMTP outside development, nothing is sent and reminders show on screen
only.

### Emailed invoices

Invoices are emailed to clients through the same settings, showing the firm's
name with `MAIL_FROM`'s address. Replies go to the person who sent it. A notice
that an address does not exist comes back to `MAIL_FROM`, so use a mailbox
someone reads. The PDF needs ColdFusion's `document` package, as generated
documents do.

## Virus scanner (ClamAV)

Every uploaded and generated file is scanned before anyone can download it.
On a production server (`ENVIRONMENT=production`) a file that has not passed
the scan is never served, so **install the scanner before the first upload**:
a file stored while the scanner is missing or down stays closed until it is
scanned again.

LegalCMS runs `clamdscan`, which hands each file to the `clamd` daemon. Allow
about 1.5 GB of memory for the daemon's signatures.

### Ubuntu or Debian

```bash
sudo apt-get update && sudo apt-get install -y clamav clamav-daemon
```

```bash
sudo systemctl stop clamav-freshclam && sudo freshclam
```

```bash
sudo systemctl enable --now clamav-freshclam clamav-daemon
```

The packaged `/etc/clamav/clamd.conf` already listens on a local socket
(`LocalSocket /var/run/clamav/clamd.ctl`, `LocalSocketMode 666`), which is
what `clamdscan` uses; leave it as it is. `clamav-freshclam` keeps the
signatures up to date. Check the daemon is running:

```bash
systemctl status clamav-daemon --no-pager
```

### macOS (Homebrew)

```bash
brew install clamav
```

```bash
cd "$(brew --prefix)/etc/clamav" && cp freshclam.conf.sample freshclam.conf && cp clamd.conf.sample clamd.conf
```

In both new files delete the line that says only `Example`. In `clamd.conf`
also set `LocalSocket $(brew --prefix)/var/run/clamav/clamd.sock` (write the
path out, for example `/opt/homebrew/var/run/clamav/clamd.sock`) and create
that folder. Then fetch the signatures and start the daemon:

```bash
freshclam && clamd
```

### Point LegalCMS at it

In `.env`:

| Setting | Example | |
| --- | --- | --- |
| `DOCUMENTS_SCAN_COMMAND` | `/usr/bin/clamdscan` | `/opt/homebrew/bin/clamdscan` on a Mac. Empty: files are stored as not scanned |
| `DOCUMENTS_ALLOW_UNSCANNED` | empty | Lets unscanned files be downloaded. Empty means yes only in development; production ignores it |

Restart the server. Then check, as the user ColdFusion runs as, that a clean
file passes and the standard EICAR test file is caught:

```bash
echo "hello" > /tmp/clean.txt && clamdscan --no-summary --fdpass /tmp/clean.txt
```

```bash
printf 'X5O!P%%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*' > /tmp/eicar.txt && clamdscan --no-summary --fdpass /tmp/eicar.txt
```

The first prints `/tmp/clean.txt: OK`, the second `/tmp/eicar.txt:
Eicar-Signature FOUND` (the name varies by version). Finally
`GET /api/v1/health` should show `"malwareScanner":"ok"`, and Settings › Firm
details shows **Malware scanner: Answering**. `not_configured` means
`DOCUMENTS_SCAN_COMMAND` is empty; `not_answering` means the command ran but
did not pass a clean file, which is usually `clamd` not running or its socket
not readable.

### After the scanner was missing or down

Files stored meanwhile are `not_scanned` or `failed` and cannot be
downloaded. Once the health check says `ok`, someone with the
`firm.settings.manage` permission (an owner) opens Settings › Firm details and
chooses **Scan waiting files** under **Malware scanner**, once for each firm.
It scans in batches of 25 and is refused while the scanner is not answering.
One file can also be scanned again from its document with **Scan again**. An
infected file is never scanned again. Each new result, with the one before
it, is in the change log.
