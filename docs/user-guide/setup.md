# Setup

The firm's own lists: how it classifies matters, what extra details it keeps on
them, and how it numbers things. Usually done once, by the owner.

Seeing these screens needs **View setup data**; changing them needs **Manage
setup data**.

## Screens

| Screen | What it is for |
| --- | --- |
| Settings › Matter types | Practice areas, the matter types in each, and optional subtypes |
| Settings › Stages & fields | Stages a matter moves through, reporting groups, how long files are kept, and custom fields |
| Settings › Numbering | How matter, client and billing numbers look, and the next one |
| Settings › Document templates | See [Documents and templates](documents-and-templates.md#write-a-template) |
| Settings › Billing rates | See [Billing](billing.md#set-an-hourly-rate) |
| Settings › Invoice details | See [Billing](billing.md#set-what-your-invoices-say) |
| Settings › Trust accounts | See [Trust money](trust.md#set-up-a-trust-account) |
| Settings › Workflows | See [Tasks and workflows](tasks-and-workflows.md#build-a-workflow) |

## Add practice areas and matter types

A **practice area** is a broad field, such as Wills and Estates. A **matter
type** is a service within it, such as Probate application. A **subtype** is an
optional finer split. A new firm starts with none.

1. Open Settings › Matter types.
2. Choose **New practice area**, enter a **Name**, and choose **Create**.
3. Choose the new row. Its matter types appear in the next list.
4. Choose **New matter type** and create one.
5. To add subtypes, choose the matter type's row, then **New subtype**.

To retire one, edit it and turn **Active** off. Existing matters keep it.

A matter type that has matters, subtypes or its own keeping period cannot be
deleted.

## Add stages

A stage says where a matter is up to, such as "Documents drafted". It is
separate from the matter's status (open, on hold, closed).

1. Open Settings › Stages & fields.
2. Under **Stages**, type the name, choose **All matters** or one matter type,
   and set a number for its place in the order.
3. Choose **Add stage**.

Use **Switch off** to retire a stage.

## Add groups

A group collects matters for reporting, such as all matters from one referrer.
Under **Groups**, type a name and description and choose **Add group**. Then
choose the group on each matter's page.

## Set how long files are kept

> Check what the law and your insurer require first. The software suggests
> nothing.

1. Open Settings › Stages & fields and find **Keeping closed files**.
2. Choose **Every other matter**, or one matter type that needs its own period.
3. Type the number of years after closing, or tick **Permanently**.
4. Type where the period comes from, and choose **Add period**.

Changing a period also changes it for files already closed. To see them, go to
[Closed files](matters.md#see-how-long-a-file-is-kept).

## Add custom fields

Use a custom field for a detail the software does not already have, such as
"Property address".

1. Under **Custom fields**, type the **Label**. Check the key that fills in
   beside it: this is the field's permanent name and cannot be changed later.
2. Choose the kind: Text, Number, Date, Yes no, or Choice. For Choice, type the
   choices separated by commas.
3. Choose **All matters** or one matter type.
4. Tick **Required** if a matter cannot be opened without it.
5. Choose **Add field**.

A field that already holds values can be switched off but not deleted. Custom
fields can also [decide whether a workflow step is included](tasks-and-workflows.md#build-a-workflow).

## Change how numbers look

1. Open Settings › Numbering and edit a row, such as matters.
2. Change the **Prefix**, the number of **Digits** or the **Next value**. The
   next number is previewed as you type.
3. Choose **Save**.

The next value can only go up, so no number is ever used twice. Numbers
already given do not change.
