<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { listInvoices, type Invoice } from '@/modules/billing/api'
import {
  AUTHORITY_BASES,
  BASIS_LABELS,
  PAYMENT_FORMS,
  RECEIPT_FORMS,
  STATEMENT_REASONS,
  closeLedger,
  createAuthority,
  formatMoney,
  getLedger,
  getTransaction,
  isDebit,
  labelOf,
  listLedgers,
  newIdempotencyKey,
  preparePayment,
  recordReceipt,
  recordStatement,
  recordTransfer,
  reverseTransaction,
  revokeAuthority,
  sydneyToday,
  type AuthorityBasis,
  type LedgerEntry,
  type TrustAuthority,
  type TrustLedger,
} from '../api'
import PreparedPayments from '../components/PreparedPayments.vue'

/**
 * One trust ledger: the person and matter it is for, every entry with the
 * running balance, the written authorities money can be withdrawn on, and
 * the statements given. Receipts, payments, transfers and reversals are
 * posted from here. A payment or transfer needs an authority on this
 * ledger and can never take it below nothing. A payment is only prepared
 * here: it is posted when someone else authorises it.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const canReceipt = computed(() => auth.can('trust.receipt'))
const canWithdraw = computed(() => auth.can('trust.withdraw'))
const canReconcile = computed(() => auth.can('trust.reconcile'))
const canManage = computed(() => auth.can('trust.manage'))

const ledger = ref<TrustLedger | null>(null)
const failure = ref<string | null>(null)
const notice = ref<string | null>(null)
const period = reactive({ from: '', to: '' })
const prepared = ref<InstanceType<typeof PreparedPayments> | null>(null)
const open = computed(() => ledger.value?.status === 'open')
const activeAuthorities = computed(() =>
  (ledger.value?.authorities ?? []).filter((a) => a.status === 'active' && a.remaining !== '0.00'),
)

async function load() {
  failure.value = null
  try {
    ledger.value = await getLedger(Number(props.id), {
      from: period.from || undefined,
      to: period.to || undefined,
    })
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.id, load, { immediate: true })

// ---- forms -----------------------------------------------------------------------------

type Mode =
  'none' | 'receipt' | 'payment' | 'transfer' | 'authority' | 'statement' | 'reverse' | 'revoke'
const mode = ref<Mode>('none')
const busy = ref(false)
const errors = ref<Record<string, string>>({})
// One key per posting the user starts; a retry sends the same key.
let postingKey = ''

const receiptFormOptions = RECEIPT_FORMS.map((f) => ({ label: labelOf(f), value: f }))
const paymentFormOptions = PAYMENT_FORMS.map((f) => ({ label: f.toUpperCase(), value: f }))
const basisOptions = AUTHORITY_BASES.map((b) => ({ label: BASIS_LABELS[b], value: b }))
const reasonOptions = STATEMENT_REASONS.map((r) => ({ label: labelOf(r), value: r }))
const authorityOptions = computed(() =>
  activeAuthorities.value.map((a) => ({
    label: `${BASIS_LABELS[a.basis]}: ${formatMoney(a.remaining)} left${a.payeeName ? `, to ${a.payeeName}` : ''}`,
    value: a.id,
  })),
)

const invoices = ref<Invoice[]>([])
const invoiceOptions = computed(() =>
  invoices.value.map((i) => ({
    label: `${i.invoiceNumber} (${formatMoney(i.outstanding)} owing)`,
    value: i.id,
  })),
)
const targets = ref<TrustLedger[]>([])
const targetOptions = computed(() =>
  targets.value
    .filter((l) => l.id !== ledger.value?.id)
    .map((l) => ({ label: `${l.ledgerNumber}: ${l.personName} (${l.matterNumber})`, value: l.id })),
)

const receipt = reactive({
  amount: '',
  receivedOn: sydneyToday(),
  paymentForm: 'eft',
  payerName: '',
  reference: '',
  purpose: '',
  drawerName: '',
  drawerBank: '',
  drawerBranch: '',
  depositedOn: '',
})
const payment = reactive({
  amount: '',
  paidOn: sydneyToday(),
  paymentForm: 'eft',
  payeeName: '',
  reference: '',
  purpose: '',
  authorityId: null as number | null,
  invoiceId: null as number | null,
})
const transfer = reactive({
  toLedgerId: null as number | null,
  amount: '',
  transferredOn: sydneyToday(),
  purpose: '',
  authorityId: null as number | null,
})
const authority = reactive({
  basis: 'client_direction' as AuthorityBasis,
  givenByName: '',
  givenOn: sydneyToday(),
  effectiveOn: '',
  amountLimit: '',
  payeeName: '',
  description: '',
  invoiceId: null as number | null,
  billGivenOn: '',
})
const statement = reactive({
  periodFrom: '',
  periodTo: sydneyToday(),
  reason: 'request',
  sentToName: '',
})
const reversal = reactive({ id: 0, version: 0, label: '', reason: '' })
const revocation = reactive({ id: 0, version: 0, reason: '' })

async function loadInvoices() {
  if (!ledger.value) return
  try {
    invoices.value = (
      await listInvoices({ matterId: ledger.value.matterId, unpaid: true }, 1, 100)
    ).items
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function start(next: Mode) {
  errors.value = {}
  notice.value = null
  postingKey = newIdempotencyKey()
  const today = sydneyToday()
  if (next === 'receipt') {
    Object.assign(receipt, {
      amount: '',
      receivedOn: today,
      paymentForm: 'eft',
      payerName: ledger.value?.personName ?? '',
      reference: '',
      purpose: '',
      drawerName: '',
      drawerBank: '',
      drawerBranch: '',
      depositedOn: '',
    })
  } else if (next === 'payment') {
    Object.assign(payment, {
      amount: '',
      paidOn: today,
      paymentForm: 'eft',
      payeeName: '',
      reference: '',
      purpose: '',
      authorityId: authorityOptions.value[0]?.value ?? null,
      invoiceId: null,
    })
    await loadInvoices()
  } else if (next === 'transfer') {
    Object.assign(transfer, {
      toLedgerId: null,
      amount: '',
      transferredOn: today,
      purpose: '',
      authorityId: authorityOptions.value[0]?.value ?? null,
    })
    try {
      targets.value = (
        await listLedgers({ trustAccountId: ledger.value?.trustAccountId, status: 'open' }, 1, 100)
      ).items
    } catch (e) {
      failure.value = messageOf(e)
    }
  } else if (next === 'authority') {
    Object.assign(authority, {
      basis: 'client_direction',
      givenByName: ledger.value?.personName ?? '',
      givenOn: today,
      effectiveOn: '',
      amountLimit: '',
      payeeName: '',
      description: '',
      invoiceId: null,
      billGivenOn: '',
    })
    await loadInvoices()
  } else if (next === 'statement') {
    Object.assign(statement, {
      periodFrom: period.from || today.slice(0, 4) + '-01-01',
      periodTo: today,
      reason: 'request',
      sentToName: ledger.value?.personName ?? '',
    })
  }
  mode.value = next
}

async function startReverse(entry: LedgerEntry) {
  errors.value = {}
  try {
    const found = await getTransaction(entry.transactionId)
    Object.assign(reversal, {
      id: found.id,
      version: found.version,
      label: `${labelOf(found.kind)} ${found.transactionNumber} of ${formatMoney(found.amount)}`,
      reason: '',
    })
    postingKey = newIdempotencyKey()
    mode.value = 'reverse'
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  errors.value = {}
  try {
    const done = await work()
    const debit = (done as { ledgersInDebit?: { ledgerNumber: number; balance: string }[] })
      ?.ledgersInDebit
    if (debit?.length) {
      notice.value = `Ledger ${debit.map((d) => `${d.ledgerNumber} is now ${formatMoney(d.balance)}`).join(', ')}. A ledger in debit must be put right at once and may need to be reported.`
    }
    mode.value = 'none'
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value = 'This changed since you opened it. The ledger has been reloaded.'
      mode.value = 'none'
      await load()
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}

const opt = (value: string) => value || undefined
const ledgerId = () => ledger.value?.id ?? 0

const saveReceipt = () =>
  attempt(() =>
    recordReceipt(
      {
        ledgerId: ledgerId(),
        amount: receipt.amount,
        receivedOn: receipt.receivedOn,
        paymentForm: receipt.paymentForm,
        payerName: receipt.payerName,
        purpose: receipt.purpose,
        reference: opt(receipt.reference),
        drawerName: opt(receipt.drawerName),
        drawerBank: opt(receipt.drawerBank),
        drawerBranch: opt(receipt.drawerBranch),
        depositedOn: opt(receipt.depositedOn),
      },
      postingKey,
    ),
  )
const savePayment = () =>
  attempt(() =>
    preparePayment(
      {
        ledgerId: ledgerId(),
        amount: payment.amount,
        paidOn: payment.paidOn,
        paymentForm: payment.paymentForm,
        payeeName: payment.payeeName,
        reference: payment.reference,
        purpose: payment.purpose,
        authorityId: payment.authorityId ?? 0,
        invoiceId: payment.invoiceId ?? undefined,
      },
      postingKey,
    ).then(() => prepared.value?.load()),
  )
const saveTransfer = () =>
  attempt(() =>
    recordTransfer(
      {
        fromLedgerId: ledgerId(),
        toLedgerId: transfer.toLedgerId ?? 0,
        amount: transfer.amount,
        transferredOn: transfer.transferredOn,
        purpose: transfer.purpose,
        authorityId: transfer.authorityId ?? 0,
      },
      postingKey,
    ),
  )
const saveAuthority = () =>
  attempt(() =>
    createAuthority({
      ledgerId: ledgerId(),
      basis: authority.basis,
      givenByName: authority.givenByName,
      givenOn: authority.givenOn,
      effectiveOn: opt(authority.effectiveOn),
      amountLimit: authority.amountLimit,
      payeeName: opt(authority.payeeName),
      description: authority.description,
      invoiceId: authority.invoiceId ?? undefined,
      billGivenOn: opt(authority.billGivenOn),
    }),
  )
const saveStatement = () =>
  attempt(() =>
    recordStatement({
      ledgerId: ledgerId(),
      periodFrom: statement.periodFrom,
      periodTo: statement.periodTo,
      reason: statement.reason,
      sentToName: opt(statement.sentToName),
    }),
  )
const saveReversal = () =>
  attempt(() =>
    reverseTransaction(
      reversal.id,
      { reason: reversal.reason, version: reversal.version },
      postingKey,
    ),
  )
function startRevoke(a: TrustAuthority) {
  errors.value = {}
  Object.assign(revocation, { id: a.id, version: a.version, reason: '' })
  mode.value = 'revoke'
}
const saveRevocation = () =>
  attempt(() => revokeAuthority(revocation.id, revocation.reason, revocation.version))
const close = () => attempt(() => closeLedger(ledgerId(), ledger.value?.version ?? 0))
</script>

<template>
  <div v-if="ledger" class="page">
    <div class="head">
      <div>
        <h1>Trust ledger {{ ledger.ledgerNumber }}: {{ ledger.personName }}</h1>
        <p class="sub">
          <RouterLink :to="{ name: 'matter', params: { id: ledger.matterId } }">
            {{ ledger.matterNumber }}
          </RouterLink>
          {{ ledger.matterDescription }} · {{ ledger.personAddress }} · {{ ledger.accountName }}
        </p>
      </div>
      <div class="balance" :class="{ debit: isDebit(ledger.balance) }">
        {{ formatMoney(ledger.balance) }}
        <Tag v-if="!open" value="Closed" severity="secondary" />
      </div>
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
    <Message v-if="notice" severity="warn" @close="notice = null">{{ notice }}</Message>

    <div v-if="open" class="actions">
      <Button v-if="canReceipt" label="Receipt" icon="pi pi-download" @click="start('receipt')" />
      <Button
        v-if="canWithdraw"
        label="Payment"
        icon="pi pi-upload"
        severity="secondary"
        @click="start('payment')"
      />
      <Button
        v-if="canWithdraw"
        label="Transfer"
        icon="pi pi-arrow-right-arrow-left"
        severity="secondary"
        @click="start('transfer')"
      />
      <Button
        v-if="canWithdraw"
        label="Add authority"
        icon="pi pi-verified"
        text
        @click="start('authority')"
      />
      <Button
        v-if="canReconcile"
        label="Record statement"
        icon="pi pi-envelope"
        text
        @click="start('statement')"
      />
      <Button
        v-if="canManage"
        label="Close ledger"
        icon="pi pi-lock"
        text
        severity="danger"
        @click="close"
      />
    </div>

    <Card v-if="mode !== 'none'" class="block">
      <template #title>
        {{
          {
            receipt: 'Record a receipt',
            payment: 'Prepare a payment out of trust',
            transfer: 'Transfer to another ledger',
            authority: 'Add a written authority',
            statement: 'Record a statement given',
            reverse: 'Reverse ' + reversal.label,
            revoke: 'Revoke the authority',
            none: '',
          }[mode]
        }}
      </template>
      <template #content>
        <form v-if="mode === 'receipt'" class="grid" @submit.prevent="saveReceipt">
          <label>
            Amount
            <InputText v-model="receipt.amount" inputmode="decimal" :invalid="!!errors.amount" />
            <small v-if="errors.amount" class="error">{{ errors.amount }}</small>
          </label>
          <label>
            Received on
            <InputText v-model="receipt.receivedOn" type="date" :invalid="!!errors.receivedOn" />
            <small v-if="errors.receivedOn" class="error">{{ errors.receivedOn }}</small>
          </label>
          <label>
            Form
            <Select
              v-model="receipt.paymentForm"
              :options="receiptFormOptions"
              option-label="label"
              option-value="value"
            />
          </label>
          <label>
            From
            <InputText v-model="receipt.payerName" :invalid="!!errors.payerName" />
            <small v-if="errors.payerName" class="error">{{ errors.payerName }}</small>
          </label>
          <label class="wide">
            Purpose
            <InputText
              v-model="receipt.purpose"
              placeholder="Deposit on purchase"
              :invalid="!!errors.purpose"
            />
            <small v-if="errors.purpose" class="error">{{ errors.purpose }}</small>
          </label>
          <label>
            Reference
            <InputText v-model="receipt.reference" />
          </label>
          <label>
            Deposited on
            <InputText v-model="receipt.depositedOn" type="date" :invalid="!!errors.depositedOn" />
            <small v-if="errors.depositedOn" class="error">{{ errors.depositedOn }}</small>
          </label>
          <template v-if="receipt.paymentForm === 'cheque'">
            <label>
              Drawer
              <InputText v-model="receipt.drawerName" :invalid="!!errors.drawerName" />
              <small v-if="errors.drawerName" class="error">{{ errors.drawerName }}</small>
            </label>
            <label>
              Drawer's bank and branch
              <div class="row">
                <InputText v-model="receipt.drawerBank" placeholder="Bank" />
                <InputText v-model="receipt.drawerBranch" placeholder="Branch" />
              </div>
            </label>
          </template>
          <div class="wide row">
            <Button type="submit" label="Record receipt" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'payment'" class="grid" @submit.prevent="savePayment">
          <label class="wide">
            Authority
            <Select
              v-model="payment.authorityId"
              :options="authorityOptions"
              option-label="label"
              option-value="value"
              placeholder="Add a written authority first"
              :invalid="!!errors.authorityId"
            />
            <small v-if="errors.authorityId" class="error">{{ errors.authorityId }}</small>
          </label>
          <label>
            Amount
            <InputText v-model="payment.amount" inputmode="decimal" :invalid="!!errors.amount" />
            <small v-if="errors.amount" class="error">{{ errors.amount }}</small>
          </label>
          <label>
            Paid on
            <InputText v-model="payment.paidOn" type="date" :invalid="!!errors.paidOn" />
            <small v-if="errors.paidOn" class="error">{{ errors.paidOn }}</small>
          </label>
          <label>
            By
            <Select
              v-model="payment.paymentForm"
              :options="paymentFormOptions"
              option-label="label"
              option-value="value"
              :invalid="!!errors.paymentForm"
            />
          </label>
          <label>
            Cheque number or EFT reference
            <InputText v-model="payment.reference" :invalid="!!errors.reference" />
            <small v-if="errors.reference" class="error">{{ errors.reference }}</small>
          </label>
          <label>
            To
            <InputText v-model="payment.payeeName" :invalid="!!errors.payeeName" />
            <small v-if="errors.payeeName" class="error">{{ errors.payeeName }}</small>
          </label>
          <label>
            Settles our invoice
            <Select
              v-model="payment.invoiceId"
              :options="invoiceOptions"
              option-label="label"
              option-value="value"
              show-clear
              placeholder="Not legal costs"
              :invalid="!!errors.invoiceId"
            />
            <small v-if="errors.invoiceId" class="error">{{ errors.invoiceId }}</small>
          </label>
          <label class="wide">
            Purpose
            <InputText v-model="payment.purpose" :invalid="!!errors.purpose" />
            <small v-if="errors.purpose" class="error">{{ errors.purpose }}</small>
          </label>
          <div class="wide row">
            <Button type="submit" label="Send to be authorised" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'transfer'" class="grid" @submit.prevent="saveTransfer">
          <label>
            To ledger
            <Select
              v-model="transfer.toLedgerId"
              :options="targetOptions"
              option-label="label"
              option-value="value"
              filter
              :invalid="!!errors.toLedgerId"
            />
            <small v-if="errors.toLedgerId" class="error">{{ errors.toLedgerId }}</small>
          </label>
          <label>
            Authority
            <Select
              v-model="transfer.authorityId"
              :options="authorityOptions"
              option-label="label"
              option-value="value"
              placeholder="Add a written authority first"
              :invalid="!!errors.authorityId"
            />
            <small v-if="errors.authorityId" class="error">{{ errors.authorityId }}</small>
          </label>
          <label>
            Amount
            <InputText v-model="transfer.amount" inputmode="decimal" :invalid="!!errors.amount" />
            <small v-if="errors.amount" class="error">{{ errors.amount }}</small>
          </label>
          <label>
            On
            <InputText
              v-model="transfer.transferredOn"
              type="date"
              :invalid="!!errors.transferredOn"
            />
            <small v-if="errors.transferredOn" class="error">{{ errors.transferredOn }}</small>
          </label>
          <label class="wide">
            Purpose
            <InputText v-model="transfer.purpose" :invalid="!!errors.purpose" />
            <small v-if="errors.purpose" class="error">{{ errors.purpose }}</small>
          </label>
          <div class="wide row">
            <Button type="submit" label="Transfer" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'authority'" class="grid" @submit.prevent="saveAuthority">
          <label class="wide">
            Basis
            <Select
              v-model="authority.basis"
              :options="basisOptions"
              option-label="label"
              option-value="value"
            />
          </label>
          <label v-if="authority.basis === 'costs_bill' || authority.basis === 'costs_instruction'">
            Bill
            <Select
              v-model="authority.invoiceId"
              :options="invoiceOptions"
              option-label="label"
              option-value="value"
              show-clear
              :invalid="!!errors.invoiceId"
            />
            <small v-if="errors.invoiceId" class="error">{{ errors.invoiceId }}</small>
          </label>
          <label>
            Given by
            <InputText v-model="authority.givenByName" :invalid="!!errors.givenByName" />
            <small v-if="errors.givenByName" class="error">{{ errors.givenByName }}</small>
          </label>
          <label>
            Given on
            <InputText v-model="authority.givenOn" type="date" :invalid="!!errors.givenOn" />
            <small v-if="errors.givenOn" class="error">{{ errors.givenOn }}</small>
          </label>
          <label>
            Takes effect on
            <InputText
              v-model="authority.effectiveOn"
              type="date"
              :invalid="!!errors.effectiveOn"
            />
            <small v-if="errors.effectiveOn" class="error">{{ errors.effectiveOn }}</small>
          </label>
          <label>
            Up to
            <InputText
              v-model="authority.amountLimit"
              inputmode="decimal"
              :invalid="!!errors.amountLimit"
            />
            <small v-if="errors.amountLimit" class="error">{{ errors.amountLimit }}</small>
          </label>
          <label>
            Only to
            <InputText v-model="authority.payeeName" placeholder="Anyone" />
          </label>
          <label class="wide">
            What it says
            <InputText v-model="authority.description" :invalid="!!errors.description" />
            <small v-if="errors.description" class="error">{{ errors.description }}</small>
          </label>
          <label v-if="authority.basis === 'costs_bill'">
            Bill given to the person on
            <InputText
              v-model="authority.billGivenOn"
              type="date"
              :invalid="!!errors.billGivenOn"
            />
            <small v-if="errors.billGivenOn" class="error">{{ errors.billGivenOn }}</small>
          </label>
          <p v-if="authority.basis === 'costs_bill'" class="wide hint">
            Costs can be withdrawn once 7 business days have passed since then without an objection.
            Leave "Takes effect on" empty to have that day worked out. If the person objects, revoke
            this authority.
          </p>
          <div class="wide row">
            <Button type="submit" label="Add authority" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'statement'" class="grid" @submit.prevent="saveStatement">
          <label>
            From
            <InputText v-model="statement.periodFrom" type="date" :invalid="!!errors.periodFrom" />
            <small v-if="errors.periodFrom" class="error">{{ errors.periodFrom }}</small>
          </label>
          <label>
            To
            <InputText v-model="statement.periodTo" type="date" :invalid="!!errors.periodTo" />
            <small v-if="errors.periodTo" class="error">{{ errors.periodTo }}</small>
          </label>
          <label>
            Why
            <Select
              v-model="statement.reason"
              :options="reasonOptions"
              option-label="label"
              option-value="value"
            />
          </label>
          <label>
            Sent to
            <InputText v-model="statement.sentToName" />
          </label>
          <p class="wide hint">
            Print the ledger for the same period to send with it. This records that it was given.
          </p>
          <div class="wide row">
            <Button type="submit" label="Record" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'revoke'" class="grid" @submit.prevent="saveRevocation">
          <label class="wide">
            Why
            <InputText v-model="revocation.reason" :invalid="!!errors.reason" />
            <small v-if="errors.reason" class="error">{{ errors.reason }}</small>
          </label>
          <div class="wide row">
            <Button type="submit" label="Revoke" severity="danger" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>

        <form v-if="mode === 'reverse'" class="grid" @submit.prevent="saveReversal">
          <label class="wide">
            Why
            <InputText
              v-model="reversal.reason"
              placeholder="Cheque dishonoured"
              :invalid="!!errors.reason"
            />
            <small v-if="errors.reason" class="error">{{ errors.reason }}</small>
          </label>
          <p class="wide hint">
            A new transaction with the opposite entries is recorded. The original stays on record.
          </p>
          <div class="wide row">
            <Button type="submit" label="Reverse" severity="danger" :loading="busy" />
            <Button label="Cancel" text severity="secondary" @click="mode = 'none'" />
          </div>
        </form>
      </template>
    </Card>

    <PreparedPayments ref="prepared" :ledger-id="ledger.id" @posted="load" />

    <Card class="block">
      <template #title>Entries</template>
      <template #content>
        <div class="filters">
          <InputText v-model="period.from" type="date" @change="load" />
          <InputText v-model="period.to" type="date" @change="load" />
          <span v-if="period.from" class="hint">
            Brought forward {{ formatMoney(ledger.openingBalance) }}
          </span>
        </div>
        <DataTable :value="ledger.entries" data-key="entryId" size="small">
          <template #empty>No entries.</template>
          <Column field="transactionDate" header="Date" />
          <Column header="No.">
            <template #body="{ data }">
              {{ labelOf(data.kind) }} {{ data.transactionNumber }}
            </template>
          </Column>
          <Column field="counterpartyName" header="From or to" />
          <Column field="purpose" header="Purpose" />
          <Column header="In">
            <template #body="{ data }">
              {{ isDebit(data.amount) ? '' : formatMoney(data.amount) }}
            </template>
          </Column>
          <Column header="Out">
            <template #body="{ data }">
              {{ isDebit(data.amount) ? formatMoney(-Number(data.amount)) : '' }}
            </template>
          </Column>
          <Column header="Balance">
            <template #body="{ data }">
              <span :class="{ debit: isDebit(data.balance) }">{{ formatMoney(data.balance) }}</span>
            </template>
          </Column>
          <Column header="">
            <template #body="{ data }">
              <Tag v-if="data.isReversal" value="Reversal" severity="warn" />
              <Tag v-else-if="data.status === 'reversed'" value="Reversed" severity="secondary" />
              <Button
                v-else-if="canWithdraw && !data.purposeHidden"
                label="Reverse"
                text
                size="small"
                severity="danger"
                @click="startReverse(data)"
              />
            </template>
          </Column>
        </DataTable>
      </template>
    </Card>

    <Card class="block">
      <template #title>Authorities</template>
      <template #content>
        <DataTable :value="ledger.authorities" data-key="id" size="small">
          <template #empty>No written authorities.</template>
          <Column header="Basis">
            <template #body="{ data }">{{ BASIS_LABELS[data.basis as AuthorityBasis] }}</template>
          </Column>
          <Column field="givenByName" header="Given by" />
          <Column field="givenOn" header="On" />
          <Column field="effectiveOn" header="Usable from" />
          <Column header="Up to">
            <template #body="{ data }">{{ formatMoney(data.amountLimit) }}</template>
          </Column>
          <Column header="Left">
            <template #body="{ data }">{{ formatMoney(data.remaining) }}</template>
          </Column>
          <Column field="payeeName" header="Only to" />
          <Column header="">
            <template #body="{ data }">
              <Tag v-if="data.status === 'revoked'" value="Revoked" severity="secondary" />
              <Button
                v-else-if="canWithdraw"
                label="Revoke"
                text
                size="small"
                severity="danger"
                @click="startRevoke(data)"
              />
            </template>
          </Column>
        </DataTable>
      </template>
    </Card>

    <Card>
      <template #title>Statements given</template>
      <template #content>
        <DataTable :value="ledger.statements" data-key="id" size="small">
          <template #empty>No statements recorded.</template>
          <Column field="issuedOn" header="Given" />
          <Column header="Period">
            <template #body="{ data }">{{ data.periodFrom }} to {{ data.periodTo }}</template>
          </Column>
          <Column header="Why">
            <template #body="{ data }">{{ labelOf(data.reason) }}</template>
          </Column>
          <Column field="sentToName" header="To" />
          <Column header="Closing">
            <template #body="{ data }">{{ formatMoney(data.closingBalance) }}</template>
          </Column>
        </DataTable>
      </template>
    </Card>
  </div>
  <Message v-else-if="failure" severity="error">{{ failure }}</Message>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  margin-bottom: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.sub {
  margin: 0.25rem 0 0;
  color: var(--p-text-muted-color);
}
.balance {
  font-size: 1.5rem;
  font-weight: 600;
  display: flex;
  gap: 0.5rem;
  align-items: center;
}
.actions {
  display: flex;
  gap: 0.5rem;
  flex-wrap: wrap;
  margin-bottom: 1rem;
}
.block {
  margin-bottom: 1rem;
}
.filters {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  margin-bottom: 0.75rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.hint {
  color: var(--p-text-muted-color);
}
.debit {
  color: var(--p-red-500);
}
.error {
  color: var(--p-red-500);
}
</style>
