import { formatMoney, labelOf } from '@/modules/billing/api'
import { sydneyToday } from '@/modules/trust/api'
import {
  downloadAccount,
  ASSET_KINDS,
  DEBT_STATUSES,
  ENTITLEMENT_BASES,
  GRANT_KINDS,
  JOURNAL_LABELS,
  VALUE_BASES,
  WILL_BASES,
  commandPart,
  createPart,
  postJournal,
  removePart,
  reverseJournal,
  transferAsset,
  updatePart,
  type Debt,
  type DistributionPlan,
  type Entitlement,
  type Estate,
  type EstateAsset,
  type EstateSummary,
  type Journal,
  type Part,
  type PlanLine,
  type ProbateApplication,
  type ProbateGrant,
  type Requisition,
} from './api'
import { choicesOf, searchMatters, searchWills, type Field, type FormSpec } from './forms'

/** Every form of an estate's page. */

type Saved = { id: number; version: number }

const save = (part: Part, fixed: object, record?: Saved) => (input: Record<string, unknown>) =>
  record
    ? updatePart(part, record.id, { ...input, version: record.version })
    : createPart(part, { ...fixed, ...input })

/** A question with no fields: the answer is the button. */
const confirm = (
  title: string,
  intro: string,
  submitLabel: string,
  run: () => Promise<unknown>,
  danger = false,
): FormSpec => ({ title, intro, submitLabel, danger, fields: [], save: run })

// ---- the estate itself ---------------------------------------------------------------

const estateFields: Field[] = [
  { name: 'deceasedName', label: 'Who died', kind: 'person', hint: 'A contact, or type a name.' },
  { name: 'dateOfDeath', label: 'Date of death', kind: 'day' },
  { name: 'lastAddress', label: 'Last address' },
  { name: 'willBasis', label: 'Is there a will?', kind: 'choice', choices: choicesOf(WILL_BASES) },
  { name: 'willDated', label: 'Date of the will', kind: 'day' },
  {
    name: 'willId',
    label: 'The will, if this firm prepared it',
    kind: 'pick',
    search: searchWills,
    hint: 'Search by name.',
  },
  { name: 'note', label: 'Note', kind: 'long' },
]

export const newEstateForm = (
  matterId: number,
  created: (estate: EstateSummary) => void,
): FormSpec => ({
  title: 'Start an estate',
  intro: 'The person does not have to be a client, and no will has to be recorded here.',
  fields: estateFields,
  values: { willBasis: 'unknown' },
  submitLabel: 'Start',
  save: async (input) =>
    created(await createPart<EstateSummary>('estates', { ...input, matterId })),
})

export const estateForm = (estate: Estate, willName: string): FormSpec => ({
  title: 'Change the estate',
  fields: estateFields,
  values: { ...estate, willId: estate.willId ? { label: willName, value: estate.willId } : null },
  submitLabel: 'Save',
  save: save('estates', {}, estate),
})

export const linkForm = (estate: Estate): FormSpec => ({
  title: 'Another matter for this estate',
  intro:
    'For example the sale of the house. Only people who can see every matter of the estate can open the estate.',
  fields: [{ name: 'matterId', label: 'Matter', kind: 'pick', search: searchMatters }],
  submitLabel: 'Link',
  save: (input) => commandPart('estates', estate.id, 'link', input),
})
export const unlinkForm = (
  estate: Estate,
  matter: { id: number; matterNumber: string },
): FormSpec =>
  confirm(
    'Unlink the matter',
    `${matter.matterNumber} will no longer work on this estate. Nothing is deleted.`,
    'Unlink',
    () => commandPart('estates', estate.id, 'unlink', { matterId: matter.id }),
  )

// ---- probate -------------------------------------------------------------------------

const courtFields: Field[] = [
  { name: 'grantKind', label: 'Kind of grant', kind: 'choice', choices: choicesOf(GRANT_KINDS) },
  { name: 'courtName', label: 'Court' },
]

export const applicationForm = (estate: Estate, record?: ProbateApplication): FormSpec => ({
  title: record ? 'Change the application' : 'New application for a grant',
  fields: [
    ...courtFields,
    { name: 'applicantNames', label: 'Who is applying' },
    { name: 'courtReference', label: 'Court file number' },
    { name: 'noticePublishedOn', label: 'Notice published on', kind: 'day' },
    { name: 'noticeReference', label: 'Where, or its reference' },
    { name: 'note', label: 'Note', kind: 'long' },
  ],
  values: record ? { ...record } : { grantKind: 'probate' },
  submitLabel: 'Save',
  save: save('probate-applications', { estateId: estate.id }, record),
})

export const lodgeForm = (record: ProbateApplication): FormSpec => ({
  title: 'The application has been lodged',
  fields: [
    { name: 'lodgedOn', label: 'Lodged on', kind: 'day' },
    { name: 'courtReference', label: 'Court file number' },
  ],
  values: { lodgedOn: sydneyToday(), courtReference: record.courtReference },
  submitLabel: 'Save',
  save: (input) =>
    commandPart('probate-applications', record.id, 'lodge', { ...input, version: record.version }),
})

export const decideForm = (record: ProbateApplication): FormSpec => ({
  title: 'Refused or withdrawn',
  intro: 'For a grant, use “Record a grant” instead.',
  fields: [
    {
      name: 'outcome',
      label: 'What happened',
      kind: 'choice',
      choices: choicesOf(record.status === 'lodged' ? ['refused', 'withdrawn'] : ['withdrawn']),
    },
    { name: 'decidedOn', label: 'When', kind: 'day' },
    { name: 'outcomeNote', label: 'Why', kind: 'long' },
  ],
  values: { outcome: 'withdrawn', decidedOn: sydneyToday() },
  submitLabel: 'Save',
  save: (input) =>
    commandPart('probate-applications', record.id, 'decide', { ...input, version: record.version }),
})

export const requisitionForm = (applicationId: number, record?: Requisition): FormSpec => ({
  title: record ? 'Change the requisition' : 'The court has asked something',
  intro: 'The day to respond by is only noted here. Add a deadline on the matter to be reminded.',
  fields: [
    { name: 'raisedOn', label: 'Raised on', kind: 'day' },
    { name: 'respondBy', label: 'Respond by', kind: 'day' },
    { name: 'details', label: 'What the court asked', kind: 'long' },
  ],
  values: record ? { ...record } : { raisedOn: sydneyToday() },
  submitLabel: 'Save',
  save: save('probate-requisitions', { applicationId }, record),
})

/** A legal deadline for the day the court wants an answer by, so it is listed and reminded. */
export const deadlineForm = (estate: Estate, record: Requisition): FormSpec => {
  const open = estate.matters.filter((m) => m.status !== 'closed')
  return {
    title: 'Add a deadline',
    intro: `Due ${record.respondBy}. Like any deadline, a second person checks the date.`,
    fields: [
      {
        name: 'matterId',
        label: 'On the matter',
        kind: 'choice',
        choices: open.map((m) => ({ label: `${m.matterNumber} ${m.title}`, value: m.id })),
      },
      { name: 'remindDaysBefore', label: 'Remind days before' },
    ],
    values: { matterId: open[0]?.id, remindDaysBefore: '7' },
    submitLabel: 'Add',
    save: (input) =>
      commandPart('probate-requisitions', record.id, 'deadline', {
        ...input,
        version: record.version,
      }),
  }
}

export const answerForm = (record: Requisition): FormSpec => ({
  title: 'Answer the requisition',
  intro: record.details,
  fields: [
    { name: 'answeredOn', label: 'Answered on', kind: 'day' },
    { name: 'answer', label: 'What was answered', kind: 'long' },
  ],
  values: { answeredOn: sydneyToday() },
  submitLabel: 'Save',
  save: (input) =>
    commandPart('probate-requisitions', record.id, 'answer', { ...input, version: record.version }),
})

const grantFields: Field[] = [
  ...courtFields,
  { name: 'grantedOn', label: 'Granted on', kind: 'day' },
  { name: 'grantedTo', label: 'Granted to' },
  { name: 'grantReference', label: 'Grant number' },
  { name: 'note', label: 'Note', kind: 'long' },
]

export function grantForm(estate: Estate, record?: ProbateGrant): FormSpec {
  const lodged = estate.applications.filter((a) => a.status === 'lodged')
  const first = lodged[0]
  return {
    title: record ? 'Change the grant' : 'Record a grant',
    fields: record
      ? grantFields
      : [
          {
            name: 'applicationId',
            label: 'Made on',
            kind: 'choice',
            choices: [
              ...lodged.map((a) => ({
                label: `${labelOf(a.grantKind)}, lodged ${a.lodgedOn}`,
                value: a.id,
              })),
              { label: 'No application recorded here', value: 0 },
            ],
          },
          ...grantFields,
        ],
    values: record
      ? { ...record }
      : {
          applicationId: first?.id ?? 0,
          grantKind: first?.grantKind ?? 'probate',
          courtName: first?.courtName ?? '',
          grantedTo: first?.applicantNames ?? '',
          grantedOn: sydneyToday(),
        },
    submitLabel: 'Save',
    save: save('probate-grants', { estateId: estate.id }, record),
  }
}

// ---- assets and debts ----------------------------------------------------------------

export const assetForm = (estate: Estate, record?: EstateAsset): FormSpec => ({
  title: record ? 'Change the asset' : 'New asset',
  fields: [
    { name: 'kind', label: 'Kind', kind: 'choice', choices: choicesOf(ASSET_KINDS) },
    { name: 'description', label: 'Description' },
    { name: 'reference', label: 'Account, title or policy number' },
    {
      name: 'inEstate',
      label: 'Part of the estate',
      kind: 'flag',
      hint: 'Clear it for something that passes another way, such as a joint account.',
    },
    { name: 'ownershipNote', label: 'How it was owned', kind: 'long' },
  ],
  values: record ? { ...record } : { kind: 'bank_account' },
  submitLabel: 'Save',
  save: save('estate-assets', { estateId: estate.id }, record),
})

export const valueForm = (record: EstateAsset): FormSpec => ({
  title: `Value: ${record.description}`,
  intro: 'Values are added, never changed. The newest one is shown.',
  fields: [
    { name: 'amount', label: 'Value', kind: 'money' },
    { name: 'valuedOn', label: 'As at', kind: 'day' },
    { name: 'basis', label: 'Basis', kind: 'choice', choices: choicesOf(VALUE_BASES) },
    { name: 'source', label: 'Who says so', hint: 'For example a valuer’s report or a statement.' },
  ],
  values: { basis: 'date_of_death' },
  submitLabel: 'Add value',
  save: (input) => commandPart('estate-assets', record.id, 'value', input),
})

export function transferForm(estate: Estate, record: EstateAsset): FormSpec {
  const owed = Number(estate.summary.debtsOwed) > 0
  return {
    title: `Hand over: ${record.description}`,
    intro:
      'The beneficiary gets the asset itself. It moves no cash, and is not held back by the debts or the distribution plan.' +
      (owed ? ` The estate still owes ${formatMoney(estate.summary.debtsOwed)}.` : ''),
    fields: [
      {
        name: 'entitlementId',
        label: 'To',
        kind: 'choice',
        choices: estate.entitlements
          .filter((e) => e.verifiedAt)
          .map((e) => ({ label: `${e.beneficiaryName}: ${e.entitlement}`, value: e.id })),
        hint: 'Only beneficiaries whose entitlement has been checked.',
      },
      { name: 'amount', label: 'Value it counts as', kind: 'money' },
      { name: 'journalDate', label: 'Handed over on', kind: 'day' },
      { name: 'reference', label: 'Reference' },
    ],
    values: { amount: record.value, journalDate: sydneyToday() },
    submitLabel: 'Hand over',
    save: (input, key) => transferAsset(record.id, input, key),
  }
}

export const debtForm = (estate: Estate, record?: Debt): FormSpec => ({
  title: record ? 'Change the debt' : 'New debt or claim',
  intro: 'A debt holds money back from the beneficiaries until it is paid or rejected.',
  fields: [
    { name: 'creditorName', label: 'Owed to' },
    { name: 'description', label: 'What for' },
    { name: 'amount', label: 'Amount', kind: 'money' },
    { name: 'status', label: 'Status', kind: 'choice', choices: choicesOf(DEBT_STATUSES) },
    { name: 'note', label: 'Note', kind: 'long', hint: 'Needed when it is rejected.' },
  ],
  values: record ? { ...record } : { status: 'claimed' },
  submitLabel: 'Save',
  save: save('estate-liabilities', { estateId: estate.id }, record),
})

export const removeForm = (part: Part, id: number, name: string): FormSpec =>
  confirm('Remove', `Remove ${name} from this estate?`, 'Remove', () => removePart(part, id), true)

// ---- beneficiaries and plans ---------------------------------------------------------

export const entitlementForm = (estate: Estate, record?: Entitlement): FormSpec => ({
  title: record ? 'Change the beneficiary' : 'New beneficiary',
  intro: record?.verifiedAt ? 'Any change means it has to be checked again.' : undefined,
  fields: [
    {
      name: 'beneficiaryName',
      label: 'Beneficiary',
      kind: 'person',
      hint: 'A contact, or type a name.',
    },
    {
      name: 'basis',
      label: 'Entitled under',
      kind: 'choice',
      choices: choicesOf(ENTITLEMENT_BASES),
    },
    { name: 'entitlement', label: 'What they are entitled to', kind: 'long' },
    { name: 'sourceNote', label: 'Where it says so', hint: 'For example: clause 4 of the will.' },
  ],
  values: record ? { ...record } : { basis: 'will' },
  submitLabel: 'Save',
  save: save('estate-entitlements', { estateId: estate.id }, record),
})

export const verifyForm = (record: Entitlement): FormSpec =>
  confirm(
    'Check the entitlement',
    `${record.beneficiaryName}: ${record.entitlement} (${record.sourceNote}). You have compared this with its source and it is right.`,
    'It is right',
    () =>
      commandPart('estate-entitlements', record.id, 'verify', {
        version: record.version,
      }),
  )

const lineName = (entitlementId: number) => `line-${entitlementId}`

/** The plan's lines from one amount per beneficiary; a blank one is left out. */
export const readLines = (input: Record<string, unknown>, entitlements: { id: number }[]) =>
  entitlements
    .map((e) => ({ entitlementId: e.id, amount: String(input[lineName(e.id)] ?? '').trim() }))
    .filter((line) => line.amount !== '')

export function planForm(estate: Estate, record?: DistributionPlan): FormSpec {
  const amounts = Object.fromEntries(
    (record?.lines ?? []).map((l) => [lineName(l.entitlementId), l.amount]),
  )
  return {
    title: record ? 'Change the plan' : 'New distribution plan',
    intro: `Enter an amount for each beneficiary to be paid, and leave the others blank. ${formatMoney(estate.summary.available)} is available after debts and the reserve of the approved plan.`,
    fields: [
      { name: 'title', label: 'Title' },
      { name: 'reserveAmount', label: 'Hold back', kind: 'money' },
      { name: 'reserveReason', label: 'What for' },
      ...estate.entitlements.map((e): Field => ({
        name: lineName(e.id),
        label: e.beneficiaryName,
        kind: 'money',
        hint: e.entitlement,
      })),
    ],
    values: { ...record, ...amounts },
    submitLabel: 'Save draft',
    save: (input) => {
      const plan = {
        title: input.title,
        reserveAmount: input.reserveAmount,
        reserveReason: input.reserveReason,
        lines: readLines(input, estate.entitlements),
      }
      return save('estate-distribution-plans', { estateId: estate.id }, record)(plan)
    },
  }
}

export const approvePlanForm = (estate: Estate, record: DistributionPlan): FormSpec => ({
  title: `Approve plan ${record.planNumber}`,
  intro:
    `It pays ${formatMoney(record.total)} to ${record.lines.length} ${record.lines.length === 1 ? 'beneficiary' : 'beneficiaries'}.` +
    (estate.plans.some((p) => p.status === 'approved')
      ? ' The plan approved before stops, and what it has not paid lapses.'
      : ''),
  fields: [{ name: 'note', label: 'Note', kind: 'long' }],
  submitLabel: 'Approve',
  save: (input) =>
    commandPart('estate-distribution-plans', record.id, 'approve', {
      ...input,
      version: record.version,
    }),
})
export const discardPlanForm = (record: DistributionPlan): FormSpec =>
  confirm(
    'Discard the draft',
    `Plan ${record.planNumber} stays listed as discarded.`,
    'Discard',
    () =>
      commandPart('estate-distribution-plans', record.id, 'discard', { version: record.version }),
    true,
  )

// ---- the account ---------------------------------------------------------------------

const when: Field = { name: 'journalDate', label: 'Date', kind: 'day' }
const amount: Field = { name: 'amount', label: 'Amount', kind: 'money' }
const reference: Field = { name: 'reference', label: 'Reference' }

const post = (estate: Estate, kind: string, fixed: object = {}) => {
  return (input: Record<string, unknown>, key: string) =>
    postJournal({ ...input, ...fixed, estateId: estate.id, kind }, key)
}

export const soldForm = (estate: Estate, asset: EstateAsset): FormSpec => ({
  title: `Sold or collected: ${asset.description}`,
  intro:
    'The whole asset is turned into money. To sell part of it, first split it into two assets.',
  fields: [
    amount,
    when,
    { name: 'counterpartyName', label: 'Received from' },
    reference,
    { name: 'description', label: 'Details' },
  ],
  values: { journalDate: sydneyToday() },
  submitLabel: 'Record',
  save: post(estate, 'realisation', { assetId: asset.id }),
})

export const moneyForm = (estate: Estate, kind: 'income' | 'expense'): FormSpec => ({
  title: JOURNAL_LABELS[kind],
  fields: [
    amount,
    when,
    { name: 'counterpartyName', label: kind === 'income' ? 'Received from' : 'Paid to' },
    { name: 'description', label: 'What for' },
    reference,
  ],
  values: { journalDate: sydneyToday() },
  submitLabel: 'Record',
  save: post(estate, kind),
})

export const payDebtForm = (estate: Estate, debt: Debt): FormSpec => ({
  title: `Pay: ${debt.creditorName}`,
  intro: `${formatMoney(debt.outstanding)} is outstanding.`,
  fields: [amount, when, reference],
  values: { amount: debt.outstanding, journalDate: sydneyToday() },
  submitLabel: 'Record',
  save: post(estate, 'liability_payment', { liabilityId: debt.id }),
})

export const payLineForm = (estate: Estate, line: PlanLine): FormSpec => ({
  title: `Pay: ${line.beneficiaryName}`,
  intro: `${formatMoney(line.remaining)} is left of this line of the plan.`,
  fields: [amount, when, reference],
  values: { amount: line.remaining, journalDate: sydneyToday() },
  submitLabel: 'Record',
  save: post(estate, 'distribution', { distributionLineId: line.id }),
})

export const reverseForm = (journal: Journal): FormSpec => ({
  title: `Reverse entry ${journal.journalNumber}`,
  intro: `${JOURNAL_LABELS[journal.kind]}, ${formatMoney(journal.amount)}. Both entries stay listed. A reversal cannot itself be reversed.`,
  fields: [
    { name: 'reversedOn', label: 'Date', kind: 'day' },
    { name: 'reason', label: 'Why', kind: 'long' },
  ],
  values: { reversedOn: sydneyToday() },
  submitLabel: 'Reverse',
  danger: true,
  save: (input, key) => reverseJournal(journal.id, { ...input, version: journal.version }, key),
})

/** Whose copy of the account to print. Someone entitled to several things is listed once. */
export const printForm = (estate: Estate): FormSpec => {
  const people = estate.entitlements.filter(
    (e, i, all) => !e.contactId || all.findIndex((o) => o.contactId === e.contactId) === i,
  )
  return {
    title: 'Print for beneficiaries',
    intro:
      'A PDF of the account as it stands today. Entries that were reversed are left out. Read it before you send it: it prints the descriptions as they were typed. It is not a court form.',
    fields: [
      {
        name: 'copyFor',
        label: 'Whose copy',
        kind: 'choice',
        choices: [
          { label: 'Everyone: names each beneficiary', value: 'all' },
          ...people.map((e) => ({ label: `${e.beneficiaryName} only`, value: e.id })),
        ],
        hint: 'One person’s copy shows what the others were given as a single total.',
      },
    ],
    values: { copyFor: 'all' },
    submitLabel: 'Download',
    save: (input) =>
      downloadAccount(estate.id, input.copyFor === 'all' ? null : Number(input.copyFor)),
  }
}
