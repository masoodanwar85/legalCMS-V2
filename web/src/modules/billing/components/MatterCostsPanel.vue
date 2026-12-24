<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  DISCLOSURE_METHODS,
  createAgreement,
  createDisclosure,
  createEstimate,
  createRule,
  formatMoney,
  labelOf,
  listAgreements,
  listDisclosures,
  listEstimates,
  listRules,
  signAgreement,
  type ChargeBasis,
  type ChargingRule,
  type CostAgreement,
  type CostDisclosure,
  type CostEstimate,
  type DisclosureMethod,
} from '../api'

/**
 * A matter's costs records: how it is charged, its estimates, when costs
 * were disclosed, and its costs agreements. These record what the firm did;
 * what the law requires of each is the firm's judgement.
 */
const props = defineProps<{ matter: Matter }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('billing.manage'))

const rules = ref<ChargingRule[]>([])
const estimates = ref<CostEstimate[]>([])
const disclosures = ref<CostDisclosure[]>([])
const agreements = ref<CostAgreement[]>([])
const failure = ref<string | null>(null)
const busy = ref(false)
const errors = ref<Record<string, string>>({})
const mode = ref<'none' | 'rule' | 'estimate' | 'disclosure' | 'agreement' | 'sign'>('none')

async function load() {
  failure.value = null
  try {
    const id = props.matter.id
    ;[rules.value, estimates.value, disclosures.value, agreements.value] = await Promise.all([
      listRules(id),
      listEstimates(id),
      listDisclosures(id),
      listAgreements(id),
    ])
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.matter.id, load, { immediate: true })

const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Australia/Sydney' })

async function attempt(work: () => Promise<unknown>) {
  busy.value = true
  errors.value = {}
  try {
    await work()
    mode.value = 'none'
    await load()
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

function start(next: typeof mode.value) {
  errors.value = {}
  mode.value = next
}

// ---- forms -----------------------------------------------------------------------------

const basisOptions = [
  { label: 'Hourly', value: 'hourly' },
  { label: 'Fixed fee', value: 'fixed_fee' },
]
const methodOptions = DISCLOSURE_METHODS.map((m) => ({ label: labelOf(m), value: m }))

const ruleForm = reactive({
  effectiveFrom: today(),
  basis: 'hourly' as ChargeBasis,
  billingUnitMinutes: 6 as number | null,
  hourlyRate: '',
  fixedFeeAmount: '',
})
const estimateForm = reactive({ amountExGst: '', basis: '', providedOn: today() })
const disclosureForm = reactive({
  disclosedOn: today(),
  disclosureMethod: 'letter' as DisclosureMethod,
  recipientName: '',
  summary: '',
})
const agreementForm = reactive({ title: 'Costs agreement', termsSummary: '' })
const signForm = reactive({
  id: 0,
  version: 0,
  signedOn: today(),
  signedByName: '',
  evidenceNote: '',
})

const saveRule = () =>
  attempt(() =>
    createRule({
      matterId: props.matter.id,
      effectiveFrom: ruleForm.effectiveFrom,
      basis: ruleForm.basis,
      billingUnitMinutes: ruleForm.billingUnitMinutes ?? undefined,
      hourlyRate: ruleForm.hourlyRate || undefined,
      fixedFeeAmount: ruleForm.basis === 'fixed_fee' ? ruleForm.fixedFeeAmount : undefined,
    }),
  )
const saveEstimate = () =>
  attempt(() => createEstimate({ ...estimateForm, matterId: props.matter.id }))
const saveDisclosure = () =>
  attempt(() => createDisclosure({ ...disclosureForm, matterId: props.matter.id }))
const saveAgreement = () =>
  attempt(() => createAgreement({ ...agreementForm, matterId: props.matter.id }))

function startSign(agreement: CostAgreement) {
  Object.assign(signForm, {
    id: agreement.id,
    version: agreement.version,
    signedByName: '',
    evidenceNote: '',
  })
  start('sign')
}
const saveSign = () =>
  attempt(() =>
    signAgreement(signForm.id, {
      signedOn: signForm.signedOn,
      signedByName: signForm.signedByName,
      evidenceNote: signForm.evidenceNote || undefined,
      version: signForm.version,
    }),
  )

const agreementSeverity = (status: string) =>
  status === 'signed' ? 'success' : status === 'draft' ? 'info' : 'secondary'
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Costs</span>
        <div v-if="canManage && mode === 'none'" class="actions">
          <Button
            label="Charging rule"
            size="small"
            severity="secondary"
            outlined
            icon="pi pi-plus"
            @click="start('rule')"
          />
          <Button
            label="Estimate"
            size="small"
            severity="secondary"
            outlined
            icon="pi pi-plus"
            @click="start('estimate')"
          />
          <Button
            label="Disclosure"
            size="small"
            severity="secondary"
            outlined
            icon="pi pi-plus"
            @click="start('disclosure')"
          />
          <Button
            label="Agreement"
            size="small"
            severity="secondary"
            outlined
            icon="pi pi-plus"
            @click="start('agreement')"
          />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <h4>How it is charged</h4>
      <ul class="plain">
        <li v-for="r in rules" :key="r.id">
          From {{ r.effectiveFrom }}:
          <template v-if="r.basis === 'fixed_fee'"
            >fixed fee of {{ formatMoney(r.fixedFeeAmount) }}</template
          >
          <template v-else>
            hourly in {{ r.billingUnitMinutes }}-minute units
            <template v-if="r.hourlyRate">at {{ formatMoney(r.hourlyRate) }} an hour</template>
            <template v-else>at each person's rate</template>
          </template>
        </li>
        <li v-if="!rules.length" class="hint">Hourly at each person's rate (no rule set).</li>
      </ul>

      <h4>Estimates</h4>
      <ul class="plain">
        <li v-for="e in estimates" :key="e.id">
          Estimate {{ e.versionNumber }}: {{ formatMoney(e.amountExGst) }} plus GST, given
          {{ e.providedOn }}
          <span class="hint small">{{ e.basis }}</span>
        </li>
        <li v-if="!estimates.length" class="hint">No estimate.</li>
      </ul>

      <h4>Disclosures</h4>
      <ul class="plain">
        <li v-for="d in disclosures" :key="d.id">
          {{ d.disclosedOn }}: {{ labelOf(d.disclosureMethod) }} to {{ d.recipientName }}
        </li>
        <li v-if="!disclosures.length" class="hint">None recorded.</li>
      </ul>

      <h4>Costs agreements</h4>
      <ul class="plain">
        <li v-for="a in agreements" :key="a.id">
          {{ a.versionNumber }}. {{ a.title }}
          <Tag :value="labelOf(a.status)" :severity="agreementSeverity(a.status)" />
          <span v-if="a.signedOn" class="hint small">
            signed by {{ a.signedByName }} on {{ a.signedOn }}
          </span>
          <Button
            v-if="canManage && a.status === 'draft'"
            label="Record signature"
            text
            size="small"
            @click="startSign(a)"
          />
        </li>
        <li v-if="!agreements.length" class="hint">None.</li>
      </ul>

      <form v-if="mode === 'rule'" class="grid" @submit.prevent="saveRule">
        <label>
          From
          <InputText
            v-model="ruleForm.effectiveFrom"
            type="date"
            :invalid="!!errors.effectiveFrom"
          />
          <small v-if="errors.effectiveFrom" class="error">{{ errors.effectiveFrom }}</small>
        </label>
        <label>
          Basis
          <Select
            v-model="ruleForm.basis"
            :options="basisOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <template v-if="ruleForm.basis === 'hourly'">
          <label>
            Billing unit (minutes)
            <InputNumber v-model="ruleForm.billingUnitMinutes" :min="1" :max="60" />
            <small v-if="errors.billingUnitMinutes" class="error">{{
              errors.billingUnitMinutes
            }}</small>
          </label>
          <label>
            Matter rate an hour (empty: each person's)
            <InputText
              v-model="ruleForm.hourlyRate"
              inputmode="decimal"
              :invalid="!!errors.hourlyRate"
            />
            <small v-if="errors.hourlyRate" class="error">{{ errors.hourlyRate }}</small>
          </label>
        </template>
        <label v-else>
          Fixed fee before GST
          <InputText
            v-model="ruleForm.fixedFeeAmount"
            inputmode="decimal"
            :invalid="!!errors.fixedFeeAmount"
          />
          <small v-if="errors.fixedFeeAmount" class="error">{{ errors.fixedFeeAmount }}</small>
        </label>
        <p class="wide hint small">
          A rule is never edited. To change it, add one from a later date.
        </p>
        <div class="wide row">
          <Button type="submit" label="Add rule" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <form v-if="mode === 'estimate'" class="grid" @submit.prevent="saveEstimate">
        <label>
          Amount before GST
          <InputText
            v-model="estimateForm.amountExGst"
            inputmode="decimal"
            :invalid="!!errors.amountExGst"
          />
          <small v-if="errors.amountExGst" class="error">{{ errors.amountExGst }}</small>
        </label>
        <label>
          Given on
          <InputText v-model="estimateForm.providedOn" type="date" />
        </label>
        <label class="wide">
          How it was worked out
          <Textarea v-model="estimateForm.basis" rows="3" auto-resize :invalid="!!errors.basis" />
          <small v-if="errors.basis" class="error">{{ errors.basis }}</small>
        </label>
        <div class="wide row">
          <Button type="submit" label="Add estimate" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <form v-if="mode === 'disclosure'" class="grid" @submit.prevent="saveDisclosure">
        <label>
          Disclosed on
          <InputText
            v-model="disclosureForm.disclosedOn"
            type="date"
            :invalid="!!errors.disclosedOn"
          />
        </label>
        <label>
          How
          <Select
            v-model="disclosureForm.disclosureMethod"
            :options="methodOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label class="wide">
          To
          <InputText v-model="disclosureForm.recipientName" :invalid="!!errors.recipientName" />
          <small v-if="errors.recipientName" class="error">{{ errors.recipientName }}</small>
        </label>
        <label class="wide">
          Summary
          <Textarea v-model="disclosureForm.summary" rows="2" auto-resize />
        </label>
        <div class="wide row">
          <Button type="submit" label="Record disclosure" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <form v-if="mode === 'agreement'" class="grid" @submit.prevent="saveAgreement">
        <label class="wide">
          Title
          <InputText v-model="agreementForm.title" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label class="wide">
          Terms in brief
          <Textarea v-model="agreementForm.termsSummary" rows="3" auto-resize />
        </label>
        <div class="wide row">
          <Button type="submit" label="Add draft" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>

      <form v-if="mode === 'sign'" class="grid" @submit.prevent="saveSign">
        <label>
          Signed on
          <InputText v-model="signForm.signedOn" type="date" :invalid="!!errors.signedOn" />
          <small v-if="errors.signedOn" class="error">{{ errors.signedOn }}</small>
        </label>
        <label>
          Signed by
          <InputText v-model="signForm.signedByName" :invalid="!!errors.signedByName" />
          <small v-if="errors.signedByName" class="error">{{ errors.signedByName }}</small>
        </label>
        <label class="wide">
          Evidence (where the signed copy is)
          <InputText v-model="signForm.evidenceNote" />
        </label>
        <p class="wide hint small">Signing supersedes the matter's earlier signed agreement.</p>
        <div class="wide row">
          <Button type="submit" label="Record signature" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="mode = 'none'" />
        </div>
      </form>
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
h4 {
  margin: 0.75rem 0 0.35rem;
}
.plain {
  list-style: none;
  padding: 0;
  margin: 0;
}
.plain li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.4rem;
  padding: 0.2rem 0;
}
.row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-top: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  margin-top: 0.5rem;
}
.grid label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.error {
  color: var(--p-red-500);
}
</style>
