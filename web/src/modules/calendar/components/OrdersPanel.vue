<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { useChanges } from '../useChanges'
import {
  DEFAULT_ZONE,
  OBLIGED_PARTIES,
  ORDER_KINDS,
  ZONE_OPTIONS,
  canVerifyObligation,
  createObligation,
  createOrder,
  deleteObligation,
  deleteOrder,
  labelOf,
  scheduleObligation,
  verifyObligation,
  whenOf,
  type CourtOrder,
  type Obligation,
  type ObligedParty,
  type OrderKind,
  type Proceeding,
} from '../api'

/** The orders made and what each obliges, which can become a deadline once verified. */
const props = defineProps<{ proceeding: Proceeding; reload: () => Promise<void> }>()

const auth = useAuthStore()
const router = useRouter()
const canManage = computed(() => auth.can('proceedings.manage'))
const userId = computed(() => auth.user?.id ?? 0)
const { clear, busy, failure, errors, run, confirmRemove } = useChanges(() => props.reload())

const orderKindOptions = ORDER_KINDS.map((value) => ({ label: labelOf(value), value }))
const obligedOptions = OBLIGED_PARTIES.map((value) => ({ label: labelOf(value), value }))

// ---- orders ----------------------------------------------------------------------------

const adding = ref(false)
const form = reactive({
  madeOn: '',
  kind: 'interlocutory' as OrderKind,
  judicialOfficer: '',
  summary: '',
  sourceReference: '',
  hearingId: null as number | null,
})
const hearingOptions = computed(() =>
  (props.proceeding.hearings ?? []).map((h) => ({
    label: `${labelOf(h.kind)} ${whenOf(h.listedOn, h.listedTime, h.timezone)}`,
    value: h.id,
  })),
)

function start() {
  clear()
  Object.assign(form, {
    madeOn: '',
    kind: 'interlocutory',
    judicialOfficer: '',
    summary: '',
    sourceReference: '',
    hearingId: null,
  })
  adding.value = true
}
defineExpose({ start })

async function add() {
  const { hearingId, ...order } = form
  const input = {
    ...order,
    proceedingId: props.proceeding.id,
    ...(hearingId ? { hearingId } : {}),
  }
  if (await run(() => createOrder(input))) adding.value = false
}

// ---- obligations -------------------------------------------------------------------------

const obligationFor = ref<CourtOrder | null>(null)
const obligation = reactive({
  description: '',
  pageReference: '',
  obligedParty: 'us' as ObligedParty,
  dueOn: '',
  dueTime: '',
  timezone: DEFAULT_ZONE,
})

function startObligation(found: CourtOrder) {
  clear()
  obligationFor.value = found
  Object.assign(obligation, {
    description: '',
    pageReference: '',
    obligedParty: 'us',
    dueOn: '',
    dueTime: '',
    timezone: DEFAULT_ZONE,
  })
}

async function saveObligation() {
  const order = obligationFor.value
  if (!order) return
  if (await run(() => createObligation({ ...obligation, courtOrderId: order.id })))
    obligationFor.value = null
}

const scheduling = ref<Obligation | null>(null)
const scheduleMatterId = ref<number | null>(null)
const matterOptions = computed(() =>
  props.proceeding.matters.map((m) => ({
    label: `${m.matterNumber} ${m.title}`,
    value: m.matterId,
  })),
)

function startSchedule(found: Obligation) {
  if (matterOptions.value.length <= 1) {
    run(() => scheduleObligation(found.id, found.version))
    return
  }
  clear()
  scheduling.value = found
  scheduleMatterId.value = null
}

async function saveSchedule() {
  const found = scheduling.value
  const matterId = scheduleMatterId.value
  if (!found || !matterId) return
  if (await run(() => scheduleObligation(found.id, found.version, matterId)))
    scheduling.value = null
}

function closeDialog() {
  obligationFor.value = null
  scheduling.value = null
  clear()
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Orders</span>
        <div v-if="canManage && !adding" class="actions">
          <Button label="Add order" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message
        v-if="failure && !obligationFor && !scheduling"
        severity="error"
        @close="failure = null"
        >{{ failure }}</Message
      >
      <form v-if="adding" class="grid" @submit.prevent="add">
        <label class="wide">
          Summary
          <InputText v-model="form.summary" :invalid="!!errors.summary" />
          <small v-if="errors.summary" class="error">{{ errors.summary }}</small> </label
        ><label>
          Made on
          <InputText v-model="form.madeOn" type="date" :invalid="!!errors.madeOn" />
          <small v-if="errors.madeOn" class="error">{{ errors.madeOn }}</small> </label
        ><label>
          Kind
          <Select
            v-model="form.kind"
            :options="orderKindOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Made by
          <InputText v-model="form.judicialOfficer" :invalid="!!errors.judicialOfficer" />
          <small v-if="errors.judicialOfficer" class="error">{{
            errors.judicialOfficer
          }}</small> </label
        ><label>
          Reference
          <InputText
            v-model="form.sourceReference"
            placeholder="Sealed order ref"
            :invalid="!!errors.sourceReference"
          />
          <small v-if="errors.sourceReference" class="error">{{
            errors.sourceReference
          }}</small> </label
        ><label v-if="hearingOptions.length">
          At listing
          <Select
            v-model="form.hearingId"
            :options="hearingOptions"
            option-label="label"
            option-value="value"
            show-clear
            placeholder="None"
          />
        </label>
        <div class="wide row">
          <Button
            type="submit"
            label="Add order"
            size="small"
            :loading="busy"
            :disabled="!form.madeOn || !form.summary.trim()"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <div v-for="o in proceeding.orders ?? []" :key="o.id" class="order">
        <div class="row">
          <span class="grow">
            <strong>{{ o.madeOn }}</strong> {{ labelOf(o.kind) }} · {{ o.summary }}
            <span class="hint small">{{
              [o.judicialOfficer, o.sourceReference].filter(Boolean).join(' · ')
            }}</span>
          </span>
          <Button
            v-if="canManage"
            label="Add obligation"
            size="small"
            text
            @click="startObligation(o)"
          />
          <Button
            v-if="canManage"
            icon="pi pi-trash"
            text
            size="small"
            severity="secondary"
            aria-label="Delete order"
            @click="confirmRemove('this order and its obligations', () => deleteOrder(o.id))"
          />
        </div>
        <ul class="list obligations">
          <li v-for="ob in o.obligations" :key="ob.id">
            <span class="grow">
              {{ ob.description }}
              <span class="hint small">
                {{ labelOf(ob.obligedParty) }} · {{ ob.pageReference }}
                <template v-if="ob.dueOn">
                  · due {{ whenOf(ob.dueOn, ob.dueTime, ob.timezone) }}</template
                >
              </span>
            </span>
            <Tag
              v-if="ob.deadlineId"
              value="Deadline set"
              severity="success"
              class="link"
              @click="router.push({ name: 'deadline', params: { id: ob.deadlineId } })"
            />
            <Tag
              v-else-if="ob.verifiedAt"
              :value="`Verified by ${ob.verifiedBy}`"
              severity="success"
            />
            <Tag v-else value="Not verified" severity="warn" />
            <Button
              v-if="canVerifyObligation(ob, userId, auth.can)"
              label="Verify"
              size="small"
              text
              @click="run(() => verifyObligation(ob.id, ob.version))"
            />
            <Button
              v-if="auth.can('calendar.manage') && ob.verifiedAt && !ob.deadlineId && ob.dueOn"
              label="Make deadline"
              size="small"
              text
              @click="startSchedule(ob)"
            />
            <Button
              v-if="canManage && !ob.deadlineId"
              icon="pi pi-times"
              text
              size="small"
              severity="secondary"
              aria-label="Remove obligation"
              @click="confirmRemove('this obligation', () => deleteObligation(ob.id))"
            />
          </li>
        </ul>
      </div>
      <p v-if="!(proceeding.orders ?? []).length" class="hint">No orders recorded.</p>

      <Dialog
        :visible="!!obligationFor"
        modal
        header="Obligation under this order"
        :style="{ width: 'min(36rem, 95vw)' }"
        @update:visible="closeDialog"
      >
        <form class="grid" @submit.prevent="saveObligation">
          <Message v-if="failure" severity="error" class="wide">{{ failure }}</Message>
          <label class="wide">
            What must be done
            <Textarea
              v-model="obligation.description"
              rows="2"
              auto-resize
              :invalid="!!errors.description"
            />
            <small v-if="errors.description" class="error">{{ errors.description }}</small>
          </label>
          <label>
            Where in the order
            <InputText
              v-model="obligation.pageReference"
              placeholder="Order 3, page 2"
              :invalid="!!errors.pageReference"
            />
            <small v-if="errors.pageReference" class="error">{{ errors.pageReference }}</small>
          </label>
          <label>
            By whom
            <Select
              v-model="obligation.obligedParty"
              :options="obligedOptions"
              option-label="label"
              option-value="value"
            />
          </label>
          <label>
            Due
            <InputText v-model="obligation.dueOn" type="date" :invalid="!!errors.dueOn" />
          </label>
          <label>
            Time
            <InputText v-model="obligation.dueTime" type="time" :invalid="!!errors.dueTime" />
          </label>
          <label class="wide">
            Time zone
            <Select
              v-model="obligation.timezone"
              :options="ZONE_OPTIONS"
              option-label="label"
              option-value="value"
            />
          </label>
          <p class="wide hint small">
            Copy the date exactly as the order states it. A second person verifies it before it
            becomes a deadline.
          </p>

          <div class="wide"><Button type="submit" label="Add obligation" :loading="busy" /></div>
        </form>
      </Dialog>

      <Dialog
        :visible="!!scheduling"
        modal
        header="Which matter is the deadline for?"
        :style="{ width: 'min(30rem, 95vw)' }"
        @update:visible="closeDialog"
      >
        <form class="stack" @submit.prevent="saveSchedule">
          <Message v-if="failure" severity="error">{{ failure }}</Message>
          <Select
            v-model="scheduleMatterId"
            :options="matterOptions"
            option-label="label"
            option-value="value"
            placeholder="Matter"
            aria-label="Matter"
          />
          <div>
            <Button
              type="submit"
              label="Make deadline"
              :disabled="!scheduleMatterId"
              :loading="busy"
            />
          </div>
        </form>
      </Dialog>
    </template>
  </Card>
</template>

<style scoped src="../proceeding.css"></style>

<style scoped>
.order + .order {
  margin-top: 1rem;
}
.obligations {
  margin-left: 1.5rem;
}
</style>
