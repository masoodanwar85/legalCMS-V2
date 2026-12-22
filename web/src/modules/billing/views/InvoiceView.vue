<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  addInvoiceLine,
  creditInvoice,
  discardInvoice,
  downloadInvoice,
  downloadSentInvoice,
  dropInvoiceLine,
  emailBadge,
  formatMinutes,
  formatMoney,
  getInvoice,
  issueInvoice,
  labelOf,
  newIdempotencyKey,
  updateInvoice,
  type Invoice,
  type InvoiceEmail,
  type TaxCode,
} from '../api'
import ChooseWorkDialog from '../components/ChooseWorkDialog.vue'
import EmailInvoiceDialog from '../components/EmailInvoiceDialog.vue'

/**
 * One invoice. A draft can gain and lose lines and be thrown away; issuing
 * numbers it and fixes it for good. An issued invoice is reduced only by a
 * credit note, can be emailed to the client, and shows its payments and the
 * emails that carried it. Either can be downloaded as a PDF.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const router = useRouter()

const invoice = ref<Invoice | null>(null)
const failure = ref<string | null>(null)
const notice = ref<string | null>(null)
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const mode = ref<'none' | 'line' | 'credit' | 'issue'>('none')

const isDraft = computed(() => invoice.value?.status === 'draft')
const canManage = computed(() => auth.can('billing.manage') && isDraft.value)
const canIssue = computed(() => auth.can('billing.issue'))

async function load() {
  failure.value = null
  try {
    invoice.value = await getInvoice(Number(props.id))
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.id, load, { immediate: true })

async function attempt(work: () => Promise<Invoice | void>) {
  busy.value = true
  errors.value = {}
  try {
    const result = await work()
    if (result) invoice.value = result
    mode.value = 'none'
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value = 'Someone changed this invoice since you opened it. It has been reloaded.'
      await load()
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}

// ---- draft -------------------------------------------------------------------------------

const lineForm = reactive({ description: '', amountExGst: '', taxCode: 'gst' as TaxCode })
const taxOptions = [
  { label: 'GST', value: 'gst' },
  { label: 'GST-free', value: 'gst_free' },
]
const saveLine = () =>
  attempt(async () => {
    const changed = await addInvoiceLine(invoice.value!.id, { ...lineForm, kind: 'fee' })
    Object.assign(lineForm, { description: '', amountExGst: '' })
    return changed
  })
const dropLine = (lineId: number) => attempt(() => dropInvoiceLine(invoice.value!.id, lineId))

const dueOn = ref('')
const saveDue = () =>
  attempt(() =>
    updateInvoice(invoice.value!.id, { dueOn: dueOn.value, version: invoice.value!.version }),
  )

async function discard() {
  if (!invoice.value) return
  await attempt(async () => {
    await discardInvoice(invoice.value!.id)
    router.push({ name: 'matter', params: { id: invoice.value!.matterId } })
  })
}

const choosing = ref(false)

// ---- PDF and email -----------------------------------------------------------------------

const emailing = ref(false)
const downloading = ref(false)

async function download(work: () => Promise<void>) {
  downloading.value = true
  try {
    await work()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    downloading.value = false
  }
}

async function onEmailed(email: InvoiceEmail) {
  if (email.status === 'sent') {
    notice.value = `Emailed to ${email.sentTo.replace(/,/g, ', ')}.`
  } else if (email.status === 'logged') {
    notice.value =
      'This is a test server with no email set up, so the email was written to its log and not sent.'
  }
  await load()
}

const sentAt = (email: InvoiceEmail) =>
  new Date(email.createdAt).toLocaleString('en-AU', { dateStyle: 'medium', timeStyle: 'short' })

// ---- issue -------------------------------------------------------------------------------

// One key per issue the user starts: a retry after a dropped connection
// sends the same key, and the server answers with the first issue.
let issueKey = ''
function startIssue() {
  issueKey = newIdempotencyKey()
  dueOn.value = invoice.value?.dueOn ?? ''
  mode.value = 'issue'
}
const issue = () =>
  attempt(async () => {
    const issued = await issueInvoice(
      invoice.value!.id,
      invoice.value!.version,
      issueKey,
      dueOn.value || undefined,
    )
    notice.value = `Issued as ${issued.invoiceNumber}.`
    return issued
  })

// ---- credit ------------------------------------------------------------------------------

const creditForm = reactive({ amount: '', reason: '' })
const saveCredit = () =>
  attempt(async () => {
    const changed = await creditInvoice(invoice.value!.id, creditForm.amount, creditForm.reason)
    Object.assign(creditForm, { amount: '', reason: '' })
    return changed
  })
</script>

<template>
  <div class="page">
    <div class="head">
      <h1>
        {{ invoice?.invoiceNumber || 'Draft invoice' }}
        <Tag
          v-if="invoice"
          :value="labelOf(invoice.status)"
          :severity="invoice.status === 'issued' ? 'success' : 'info'"
        />
      </h1>
      <Button
        v-if="invoice"
        :label="`${invoice.matterNumber} ${invoice.matterTitle}`"
        icon="pi pi-folder"
        text
        @click="router.push({ name: 'matter', params: { id: invoice.matterId } })"
      />
    </div>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
    <Message v-if="notice" severity="success" @close="notice = null">{{ notice }}</Message>

    <template v-if="invoice">
      <Card class="block">
        <template #content>
          <div class="facts">
            <div><span class="hint small">To</span>{{ invoice.billToName || 'No client' }}</div>
            <div v-if="invoice.issuedOn">
              <span class="hint small">Issued</span>{{ invoice.issuedOn }}
            </div>
            <div><span class="hint small">Due</span>{{ invoice.dueOn || 'On issue' }}</div>
            <div>
              <span class="hint small">Before GST</span>{{ formatMoney(invoice.subtotalExGst) }}
            </div>
            <div><span class="hint small">GST</span>{{ formatMoney(invoice.gstTotal) }}</div>
            <div>
              <span class="hint small">Total</span><strong>{{ formatMoney(invoice.total) }}</strong>
            </div>
            <template v-if="!isDraft">
              <div><span class="hint small">Paid</span>{{ formatMoney(invoice.paid) }}</div>
              <div><span class="hint small">Credited</span>{{ formatMoney(invoice.credited) }}</div>
              <div>
                <span class="hint small">Owing</span
                ><strong>{{ formatMoney(invoice.outstanding) }}</strong>
              </div>
            </template>
          </div>

          <div class="row">
            <Button
              v-if="canManage"
              label="Add unbilled work"
              icon="pi pi-list-check"
              text
              @click="choosing = true"
            />
            <Button
              v-if="canManage"
              label="Add a line"
              icon="pi pi-plus"
              text
              @click="mode = 'line'"
            />
            <Button
              v-if="isDraft && canIssue"
              label="Issue"
              icon="pi pi-send"
              @click="startIssue"
            />
            <Button
              v-if="canManage"
              label="Discard draft"
              icon="pi pi-trash"
              text
              severity="danger"
              @click="discard"
            />
            <Button
              v-if="!isDraft && canIssue"
              label="Email to client"
              icon="pi pi-envelope"
              @click="emailing = true"
            />
            <Button
              label="Download PDF"
              icon="pi pi-download"
              text
              :loading="downloading"
              @click="download(() => downloadInvoice(invoice!.id))"
            />
            <Button
              v-if="!isDraft && canIssue && invoice.outstanding !== '0.00'"
              label="Credit"
              icon="pi pi-minus-circle"
              text
              @click="mode = 'credit'"
            />
          </div>

          <form v-if="mode === 'line'" class="grid" @submit.prevent="saveLine">
            <label class="wide">
              Description
              <InputText v-model="lineForm.description" :invalid="!!errors.description" />
              <small v-if="errors.description" class="error">{{ errors.description }}</small>
            </label>
            <label>
              Amount before GST
              <InputText
                v-model="lineForm.amountExGst"
                inputmode="decimal"
                :invalid="!!errors.amountExGst"
              />
              <small v-if="errors.amountExGst" class="error">{{ errors.amountExGst }}</small>
            </label>
            <label>
              GST
              <Select
                v-model="lineForm.taxCode"
                :options="taxOptions"
                option-label="label"
                option-value="value"
              />
            </label>
            <div class="wide row">
              <Button type="submit" label="Add" size="small" :loading="busy" />
              <Button
                label="Cancel"
                size="small"
                text
                severity="secondary"
                @click="mode = 'none'"
              />
            </div>
          </form>

          <form v-if="mode === 'issue'" class="grid" @submit.prevent="issue">
            <label>
              Due on (empty: the firm's payment terms)
              <InputText v-model="dueOn" type="date" :invalid="!!errors.dueOn" />
              <small v-if="errors.dueOn" class="error">{{ errors.dueOn }}</small>
            </label>
            <p class="wide hint small">
              Issuing numbers the invoice and fixes it for good. After that it can only be credited.
            </p>
            <div class="wide row">
              <Button type="submit" label="Issue now" size="small" :loading="busy" />
              <Button
                label="Cancel"
                size="small"
                text
                severity="secondary"
                @click="mode = 'none'"
              />
            </div>
          </form>

          <form v-if="mode === 'credit'" class="grid" @submit.prevent="saveCredit">
            <label>
              Amount including GST
              <InputText
                v-model="creditForm.amount"
                inputmode="decimal"
                :invalid="!!errors.amount"
              />
              <small v-if="errors.amount" class="error">{{ errors.amount }}</small>
            </label>
            <label class="wide">
              Reason
              <InputText v-model="creditForm.reason" :invalid="!!errors.reason" />
              <small v-if="errors.reason" class="error">{{ errors.reason }}</small>
            </label>
            <div class="wide row">
              <Button type="submit" label="Issue credit note" size="small" :loading="busy" />
              <Button
                label="Cancel"
                size="small"
                text
                severity="secondary"
                @click="mode = 'none'"
              />
            </div>
          </form>
        </template>
      </Card>

      <Card class="block">
        <template #title>Lines</template>
        <template #content>
          <DataTable :value="invoice.lines" data-key="id" size="small">
            <template #empty>Nothing on this invoice yet.</template>
            <Column field="workDate" header="Date" />
            <Column field="description" header="Description" />
            <Column header="Time">
              <template #body="{ data }">{{ formatMinutes(data.minutes) }}</template>
            </Column>
            <Column header="Before GST">
              <template #body="{ data }">{{ formatMoney(data.amountExGst) }}</template>
            </Column>
            <Column header="GST">
              <template #body="{ data }">{{ formatMoney(data.gstAmount) }}</template>
            </Column>
            <Column v-if="canManage" header="">
              <template #body="{ data }">
                <Button
                  icon="pi pi-times"
                  text
                  size="small"
                  aria-label="Remove line"
                  @click="dropLine(data.id)"
                />
              </template>
            </Column>
          </DataTable>
        </template>
      </Card>

      <Card v-if="invoice.emails?.length" class="block">
        <template #title>Emails</template>
        <template #content>
          <DataTable :value="invoice.emails" data-key="id" size="small">
            <Column header="When">
              <template #body="{ data }">{{ sentAt(data) }}</template>
            </Column>
            <Column header="To">
              <template #body="{ data }">
                {{ data.sentTo.replace(/,/g, ', ') }}
                <span v-if="data.copiedTo" class="hint small">
                  copy to {{ data.copiedTo.replace(/,/g, ', ') }}
                </span>
              </template>
            </Column>
            <Column field="sentByName" header="By" />
            <Column header="">
              <template #body="{ data }">
                <Tag
                  :value="emailBadge(data.status).label"
                  :severity="emailBadge(data.status).severity"
                />
              </template>
            </Column>
            <Column header="">
              <template #body="{ data }">
                <Button
                  icon="pi pi-download"
                  text
                  size="small"
                  aria-label="Download the PDF that was attached"
                  @click="download(() => downloadSentInvoice(data.id))"
                />
              </template>
            </Column>
          </DataTable>
        </template>
      </Card>

      <Card v-if="invoice.creditNotes?.length" class="block">
        <template #title>Credit notes</template>
        <template #content>
          <DataTable :value="invoice.creditNotes" data-key="id" size="small">
            <Column field="creditNumber" header="Number" />
            <Column field="issuedOn" header="Issued" />
            <Column header="Amount">
              <template #body="{ data }">{{ formatMoney(data.total) }}</template>
            </Column>
            <Column field="reason" header="Reason" />
          </DataTable>
        </template>
      </Card>

      <Card v-if="invoice.payments?.length" class="block">
        <template #title>Payments</template>
        <template #content>
          <DataTable :value="invoice.payments" data-key="id" size="small">
            <Column field="receivedOn" header="Received" />
            <Column header="Method">
              <template #body="{ data }">{{ data.paymentMethod.toUpperCase() }}</template>
            </Column>
            <Column header="Amount">
              <template #body="{ data }">{{ formatMoney(data.amount) }}</template>
            </Column>
            <Column header="">
              <template #body="{ data }">
                <Tag
                  v-if="data.paymentStatus === 'reversed'"
                  value="Reversed"
                  severity="secondary"
                />
              </template>
            </Column>
          </DataTable>
        </template>
      </Card>

      <Card v-if="isDraft && canManage" class="block">
        <template #content>
          <form class="inline" @submit.prevent="saveDue">
            <label>
              Due on
              <InputText v-model="dueOn" type="date" />
            </label>
            <Button type="submit" label="Save" size="small" outlined :loading="busy" />
          </form>
        </template>
      </Card>

      <ChooseWorkDialog
        v-model:visible="choosing"
        :matter-id="invoice.matterId"
        :invoice-id="invoice.id"
        @done="(changed) => (invoice = changed)"
      />
      <EmailInvoiceDialog v-model:visible="emailing" :invoice-id="invoice.id" @sent="onEmailed" />
    </template>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.block {
  margin-bottom: 1rem;
}
.facts {
  display: flex;
  flex-wrap: wrap;
  gap: 1.5rem;
  margin-bottom: 0.75rem;
}
.facts div {
  display: flex;
  flex-direction: column;
  gap: 0.15rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  margin-top: 0.75rem;
}
.grid label,
.inline label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.inline {
  display: flex;
  align-items: flex-end;
  gap: 0.75rem;
}
.wide {
  grid-column: 1 / -1;
}
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
.error {
  color: var(--p-red-500);
}
</style>
