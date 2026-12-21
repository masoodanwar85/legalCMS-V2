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
