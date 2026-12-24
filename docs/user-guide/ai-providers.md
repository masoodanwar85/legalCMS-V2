# AI providers

LegalCMS can use AI services such as OpenAI, Claude and Gemini to help with
work like drafting probate details from documents. The firm uses its **own**
account with each service: you add the service and the firm's API key here, and
the firm is billed by that service directly.

Nothing in LegalCMS uses AI yet. Setting providers up now means they are ready
when the first AI feature arrives. Whatever AI produces will always be a draft
that a person checks and accepts.

Only the firm's owner can see this screen, unless the owner gives the
**Manage AI providers** permission to another role.

## Add a provider

1. Get an API key from the service's own website (for example, the API keys
   page of your OpenAI, Anthropic or Google AI Studio account).
2. Open **Settings › AI providers** and click **Add provider**.
3. Choose the **Service**. For a service that is not listed but works like
   OpenAI's, choose **Other (OpenAI-compatible)** and enter its **Address**.
4. Give it a **Name** if you will have more than one for the same service.
5. Paste the **API key** and click **Add**.

The key is stored encrypted. Once saved, nobody can see it again, including
you: the list shows only its last four characters, so you can tell which key is
in use.

## Choose a model and switch it on

1. Click the pencil beside the provider.
2. Click **Load models** to list the models your key can use, and choose one.
   You can also type a model's name.
3. Turn on **Switched on** and click **Save**.

A provider cannot be switched on until it has a key and a model.

## Test a provider

Click **Test**. LegalCMS asks the service for its list of models, which costs
nothing, and tells you whether the key works and whether your chosen model is
one of them. The result stays on the list under **Status**. If a test fails,
the message says why, for example that the key was refused or the account has
run out of credit.

## Which provider is used

Only providers that are switched on are used, in **Order**, lowest first. If
the first one does not answer, refuses, or is out of credit, the next one is
tried, so one service being down does not stop the work. Turn a provider off
with its switch to stop using it without losing its key.

## Change or remove a key

Edit the provider and paste the new key. Leave the box empty to keep the saved
key, or tick **Remove the saved key**. Changing the **Address** of an
"Other" provider needs the key entered again, so a saved key is never sent
somewhere new without someone who has it agreeing. To remove a provider and its key
altogether, click the bin.

## If a key cannot be saved

The message "API keys cannot be saved on this server yet" means the server has
not been set up for AI. Ask whoever runs the server (see the
[server set-up guide](../setup.md#ai-providers)).
