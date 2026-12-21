# AI module (G01, first part: providers)

`app/modules/ai`. Depends on Core only.

What it holds: the AI services each firm uses, the firm's own API key for each,
the model to ask, whether each is switched on, and the order they are tried. And
`AiGateway`, the one way the rest of the system will ask an AI for text.

**Nothing uses AI yet.** The rest of G01 comes before any feature sends a
client's document anywhere: cost of each request and a limit per firm, a record
of every request, and removing personal details first. Probate drafting (G02)
waits for those. Whatever calls the gateway saves the answer as a proposal a
person accepts, never as a decision (AGENTS.md).

## Table

`ai_providers`, one row per provider a firm adds:

| Column | |
| --- | --- |
| `kind` | One of `ProviderCatalogue`'s kinds: `openai`, `anthropic`, `gemini`, `mistral`, `deepseek`, `xai`, `groq`, `openai_compatible` |
| `name` | Unique in the firm, so a firm can hold two keys for one service |
| `is_enabled`, `priority` | Enabled rows are tried lowest `priority` first |
| `model` | Free text, checked for shape. Required before switching on |
| `base_url` | Only for `openai_compatible`; a named service always uses its own address |
| `secret_encrypted` | The key, sealed. Named so the firm export's column rule leaves it out |
| `key_hint` | Last four characters, so a person can tell which key is saved |
| `last_checked_at`, `last_check_status`, `last_check_message` | The last test. Written without moving `version`, so a test cannot make someone's open form stale |
| `version` | Optimistic locking for edits |

## Keys

- Sealed with AES-256-GCM by `AiKeyBox`, which extends Core's `SecretBox` with
  its own key, `AI_KEY_ENCRYPTION_KEY` (see [setup.md](../setup.md)). The
  database alone gives away no key. Without the setting no key can be saved
  (422, naming the setting).
- No response, change-log entry or export holds the key or the sealed value.
  `AiProviderRepository` keeps `secret_encrypted` out of its FIELDS, so no
  record built from a row can carry it. The API returns `hasKey` and `keyHint`.
- An edit that leaves `apiKey` out keeps the saved key; `removeKey: true`
  removes it.
- Changing an `openai_compatible` address needs the key in the same request
  (or `removeKey`): otherwise anyone with the permission could repoint a
  provider at their own server and press Test to receive the saved key.
- A sealed key is not yet bound to its firm and row (no GCM associated data),
  so someone with write access to the database could move one between rows.
- A provider's error that quotes the key back has it replaced with `[key]`
  before it is shown or saved.

## Talking to providers

Three wire protocols in `models/protocols/` cover every kind: OpenAI chat
completions (also Mistral, DeepSeek, xAI, Groq and any compatible server),
Anthropic Messages (API version `2026-10-21`, no sampling settings) and Gemini
`generateContent` (key in the `x-goog-api-key` header, never in the URL). A
protocol only builds requests and reads replies; `AiHttp` is the only thing that
touches the network, does not follow redirects (the key is in a header), and
never throws for a failed call. Request bodies are written by `Json`, which
keeps a string a string, unlike `serializeJSON()`.

No model ids are hard-coded: they change too often. The screen lists the models
a key can reach (`POST /ai-providers/:id/models`), and **Test** does the same
call, so testing spends nothing.

An `openai_compatible` address goes through `UrlPolicy` when saved and before
every call. Production takes only https on port 443 to a public address (no localhost,
private or reserved ranges, carrier-grade NAT, `.internal` and the like,
checked after resolving the name), so
a firm cannot point the server at machines inside its network. Development also
takes http and local addresses, for Ollama or LM Studio.

## The gateway

`AiGateway.complete( firmId, { user, system?, maxTokens? } )` tries the firm's
enabled providers in order and returns the first answer with text, with the
token counts and `passedOver` (each provider skipped and why). A provider that
cannot be reached, refuses the key, is out of credit, faults, or answers with no
text (a refusal) is passed over. Disabled providers are never called.
`Ai.NotConfigured` when none is on, `Ai.Unavailable` when none answered: callers
treat both as "carry on by hand", which is G01's acceptance test (a provider
outage does not stop core work).

## Endpoints

All need `ai.providers.manage`, granted to the owner role only.

| | |
| --- | --- |
| `GET /api/v1/ai-providers` | The firm's providers; `meta.kinds` lists the services that can be added |
| `POST /api/v1/ai-providers` | `{ kind, name?, model?, baseUrl?, apiKey?, isEnabled?, priority? }` |
| `GET`, `PATCH`, `DELETE /api/v1/ai-providers/:id` | `PATCH` takes the same fields but `kind`, and `version`, `removeKey` |
| `POST /api/v1/ai-providers/:id/test` | Lists models with the key; saves `ok` or `failed` and why |
| `POST /api/v1/ai-providers/:id/models` | The models the key can use; 502 with the provider's reason when it refuses |

Every write, including a test, is in the change log.

## Screen

**Setup › AI providers** (`web/src/modules/ai`). A list with an on/off switch,
**Test**, edit and remove; a form with the service, name, address (compatible
services only), key (never shown, only "Saved (…WXYZ)"), model with **Load
models**, and order.

## Tests

- `tests/specs/unit/ai/ProtocolsSpec.cfc`: each protocol's request and reply,
  and that request bodies keep text as text.
- `tests/specs/integration/ai/AiProvidersApiSpec.cfc`: owner only; the key never
  in a response, the change log or the export; keep, replace and remove a key;
  no switching on without a key and model; no key store, nothing saved; unsafe
  addresses refused in production; firm B gets 404 and nothing is sent; test and
  model list against a fake `AiHttp`; the gateway skips disabled providers,
  keeps the order, moves past a failure or a refusal, and never uses another
  firm's providers.

## Not built yet

- Cost per request and a firm limit (`ai_usage`), a record of every run
  (`ai_runs`), prompt versions, and redaction: the rest of G01.
- Azure OpenAI, Amazon Bedrock and Vertex AI, which sign requests differently.
  An Azure deployment's OpenAI-compatible address can be added as "Other".
- Streaming. Calls wait for the whole answer, up to `AI_TIMEOUT_SECONDS`.
