<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import Button from 'primevue/button'
import Checkbox from 'primevue/checkbox'
import Dialog from 'primevue/dialog'
import InputNumber from 'primevue/inputnumber'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import SelectButton from 'primevue/selectbutton'
import Textarea from 'primevue/textarea'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import {
  adjustTime,
  formatMoney,
  getTime,
  updateTime,
  writeOffTime,
  type TimeEntry,
  type TimeInput,
} from '../api'

/**
 * Put one unbilled time entry right: correct what was recorded, charge more
 * or less for it, or write it off. The three are separate because they are
 * recorded differently: a correction changes the entry, while the other two
 * keep what was recorded and add a reason.
 */
const props = defineProps<{ entryId: number | null }>()
const emit = defineEmits<{ close: []; saved: [] }>()

type Action = 'correct' | 'adjust' | 'writeoff'

const entry = ref<TimeEntry | null>(null)
const action = ref<Action>('correct')
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})
const busy = ref(false)

const form = reactive({
  workDate: '',
  durationMinutes: null as number | null,
  description: '',
  chargeable: true,
  direction: 'less' as 'less' | 'more',
  amount: '',
  reason: '',
})

const open = computed({
  get: () => props.entryId !== null,
  set: (value) => {
    if (!value) emit('close')
  },
})

const actions = computed(() => [
  { label: 'Correct', value: 'correct' },
  ...(entry.value?.chargeBasis === 'hourly' ? [{ label: 'Change amount', value: 'adjust' }] : []),
  { label: 'Write off', value: 'writeoff' },
])
const directions = [
  { label: 'Charge less', value: 'less' },
  { label: 'Charge more', value: 'more' },
]
const submitLabel = computed(
  () => ({ correct: 'Save', adjust: 'Change amount', writeoff: 'Write off' })[action.value],
)
/** Its amount was changed by hand, so the API no longer lets its time be priced again. */
const priceFixed = computed(() => !!entry.value?.adjustments?.length)

function fill(found: TimeEntry) {
  entry.value = found
  Object.assign(form, {
    workDate: found.workDate,
    durationMinutes: found.durationMinutes,
    description: found.description,
    chargeable: found.chargeBasis !== 'no_charge',
  })
}

async function load(id: number) {
  try {
    const found = await getTime(id)
    if (props.entryId === id) fill(found)
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(
  () => props.entryId,
  (id) => {
    entry.value = null
    action.value = 'correct'
    failure.value = null
    errors.value = {}
    Object.assign(form, { direction: 'less', amount: '', reason: '' })
    if (id !== null) load(id)
  },
  { immediate: true },
)

watch(action, () => (errors.value = {}))

/** Only what changed: sending the time or date again would price the entry again. */
function changes(from: TimeEntry): Partial<TimeInput> {
  const changed: Partial<TimeInput> = {}
  if (form.description !== from.description) changed.description = form.description
  if (form.workDate !== from.workDate) changed.workDate = form.workDate
  if (form.durationMinutes !== from.durationMinutes) {
    changed.durationMinutes = form.durationMinutes ?? 0
  }
  if (form.chargeable !== (from.chargeBasis !== 'no_charge')) changed.chargeable = form.chargeable
  return changed
}

async function run(from: TimeEntry) {
  const { id, version } = from
  if (action.value === 'writeoff') return writeOffTime(id, form.reason, version)
  if (action.value === 'adjust') {
    const amount = form.amount.trim()
    return adjustTime(id, {
      // A sign typed as well as chosen is left for the API to refuse.
      amountChange: form.direction === 'less' && amount ? `-${amount}` : amount,
      reason: form.reason,
      version,
    })
  }
  const changed = changes(from)
  if (Object.keys(changed).length) await updateTime(id, { ...changed, version })
}

async function save() {
  if (!entry.value) return
  busy.value = true
  failure.value = null
  errors.value = {}
  try {
    await run(entry.value)
    emit('saved')
    emit('close')
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value = 'This entry changed since you opened it. It has been reloaded.'
      await load(entry.value.id)
    } else if (!Object.keys(errors.value).length || errors.value.staffId) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Dialog
    v-model:visible="open"
    modal
    header="Change time"
    class="form-dialog"
    :style="{ width: 'min(36rem, 95vw)' }"
  >
    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <form v-if="entry" class="form" @submit.prevent="save">
      <p class="hint">
        {{ entry.staffName }}, {{ entry.workDate }}
        <template v-if="entry.chargeBasis === 'hourly'">
          · {{ formatMoney(entry.billableAmount) }} before GST</template
        >
      </p>

      <SelectButton
        v-model="action"
        :options="actions"
        option-label="label"
        option-value="value"
        :allow-empty="false"
        aria-label="What to do"
      />

      <template v-if="action === 'correct'">
        <Message v-if="priceFixed" severity="info">
          The amount of this entry was changed by hand, so only its description can be corrected. To
          change its time, write it off and record it again.
        </Message>
        <label>
          Date
          <InputText
            v-model="form.workDate"
            type="date"
            :disabled="priceFixed"
            :invalid="!!errors.workDate"
          />
          <small v-if="errors.workDate" class="error">{{ errors.workDate }}</small>
        </label>
        <label>
          Minutes
          <InputNumber
            v-model="form.durationMinutes"
            :min="1"
            :max="1440"
            :disabled="priceFixed"
            :invalid="!!errors.durationMinutes"
          />
          <small v-if="errors.durationMinutes" class="error">{{ errors.durationMinutes }}</small>
        </label>
        <label>
          What was done
          <Textarea
            v-model="form.description"
            rows="3"
            auto-resize
            :invalid="!!errors.description"
          />
          <small v-if="errors.description" class="error">{{ errors.description }}</small>
        </label>
        <label class="check">
          <Checkbox v-model="form.chargeable" binary :disabled="priceFixed" />
          Chargeable
        </label>
      </template>

      <template v-else>
        <template v-if="action === 'adjust'">
          <SelectButton
            v-model="form.direction"
            :options="directions"
            option-label="label"
            option-value="value"
            :allow-empty="false"
            aria-label="Less or more"
          />
          <label>
            By how much, before GST
            <InputText
              v-model="form.amount"
              inputmode="decimal"
              placeholder="0.00"
              :invalid="!!errors.amountChange"
            />
            <small v-if="errors.amountChange" class="error">{{ errors.amountChange }}</small>
          </label>
        </template>
        <p v-else class="hint">
          Written-off time stays on the matter but is never billed. This cannot be undone.
        </p>
        <label>
          Reason
          <InputText v-model="form.reason" :invalid="!!errors.reason" />
          <small v-if="errors.reason" class="error">{{ errors.reason }}</small>
        </label>
      </template>

      <div v-if="entry.adjustments?.length" class="hint small">
        <div v-for="a in entry.adjustments" :key="a.id">
          {{ formatMoney(a.amountChange) }} by {{ a.createdByName }}: {{ a.reason }}
        </div>
      </div>

      <div class="row">
        <Button
          type="submit"
          :label="submitLabel"
          :severity="action === 'writeoff' ? 'danger' : undefined"
          :loading="busy"
        />
        <Button label="Cancel" text severity="secondary" @click="emit('close')" />
      </div>
    </form>
  </Dialog>
</template>

<style scoped>
.form {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  width: min(30rem, 85vw);
}
.form label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.form label.check {
  flex-direction: row;
  align-items: center;
  gap: 0.5rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0;
}
.small {
  font-size: 0.875rem;
}
.error {
  color: var(--p-red-500);
}
</style>
