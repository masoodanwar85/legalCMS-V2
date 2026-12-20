<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Button from 'primevue/button'
import Checkbox from 'primevue/checkbox'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Select from 'primevue/select'
import Textarea from 'primevue/textarea'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { newIdempotencyKey } from '@/modules/billing/api'
import PickInput from './PickInput.vue'
import { readValues, searchContacts, startValues, type FormSpec, type Picked } from '../forms'

/**
 * One form of this module in a dialog, or a question to confirm when it has
 * no fields. Set the model to a FormSpec to open it; it is null when closed.
 */
const spec = defineModel<FormSpec | null>({ required: true })
const emit = defineEmits<{ done: []; stale: [] }>()

const values = ref<Record<string, unknown>>({})
const errors = ref<Record<string, string>>({})
const failure = ref<string | null>(null)
const busy = ref(false)
// One key for the life of the form, so a retry of the same posting sends the same one.
let key = ''

watch(
  spec,
  (now) => {
    if (!now) return
    values.value = startValues(now)
    errors.value = {}
    failure.value = null
    key = newIdempotencyKey()
  },
  { immediate: true },
)

/** Refusals about something this form has no field for. */
const others = computed(() => {
  const shown = new Set(spec.value?.fields.map((f) => f.name))
  return Object.entries(errors.value)
    .filter(([name]) => !shown.has(name))
    .map(([, message]) => message)
})

async function submit() {
  if (!spec.value || busy.value) return
  const read = readValues(spec.value.fields, values.value)
  errors.value = read.errors
  failure.value = null
  if (Object.keys(read.errors).length) return
  busy.value = true
  try {
    await spec.value.save(read.input, key)
    spec.value = null
    emit('done')
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      spec.value = null
      emit('stale')
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Dialog
    :visible="spec !== null"
    modal
    :header="spec?.title"
    :style="{ width: 'min(44rem, 95vw)' }"
    @update:visible="spec = null"
  >
    <form v-if="spec" class="grid" @submit.prevent="submit">
      <p v-if="spec.intro" class="wide intro">{{ spec.intro }}</p>
      <Message v-if="failure" class="wide" severity="error">{{ failure }}</Message>
      <Message v-for="message in others" :key="message" class="wide" severity="error">
        {{ message }}
      </Message>
      <div
        v-for="f in spec.fields"
        :key="f.name"
        class="field"
        :class="{ wide: f.kind === 'long' }"
      >
        <label :for="`estates-${f.name}`">{{ f.label }}</label>
        <Checkbox
          v-if="f.kind === 'flag'"
          :model-value="!!values[f.name]"
          binary
          :input-id="`estates-${f.name}`"
          @update:model-value="values[f.name] = $event"
        />
        <Select
          v-else-if="f.kind === 'choice'"
          v-model="values[f.name]"
          :options="f.choices"
          option-label="label"
          option-value="value"
          :label-id="`estates-${f.name}`"
          :aria-label="f.label"
          :invalid="!!errors[f.name]"
        />
        <PickInput
          v-else-if="f.kind === 'person' || f.kind === 'pick'"
          :model-value="values[f.name] as Picked"
          :search="f.search ?? searchContacts"
          :input-id="`estates-${f.name}`"
          :invalid="!!errors[f.name] || (f.kind === 'person' && !!errors.contactId)"
          @update:model-value="values[f.name] = $event"
        />
        <Textarea
          v-else-if="f.kind === 'long'"
          :id="`estates-${f.name}`"
          :model-value="values[f.name] as string"
          rows="3"
          auto-resize
          :invalid="!!errors[f.name]"
          @update:model-value="values[f.name] = $event"
        />
        <InputText
          v-else
          :id="`estates-${f.name}`"
          :model-value="values[f.name] as string"
          :type="f.kind === 'day' ? 'date' : 'text'"
          :inputmode="f.kind === 'money' ? 'decimal' : undefined"
          :invalid="!!errors[f.name]"
          @update:model-value="values[f.name] = $event"
        />
        <small v-if="errors[f.name]" class="error">{{ errors[f.name] }}</small>
        <small v-else-if="f.hint" class="hint">{{ f.hint }}</small>
      </div>
      <div class="wide row">
        <Button
          type="submit"
          :label="spec.submitLabel"
          :severity="spec.danger ? 'danger' : undefined"
          :loading="busy"
        />
        <Button label="Cancel" text severity="secondary" @click="spec = null" />
      </div>
    </form>
  </Dialog>
</template>

<style scoped>
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(16rem, 1fr));
  gap: 0.75rem;
}
.field {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.wide {
  grid-column: 1 / -1;
}
.intro {
  margin: 0;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.error {
  color: var(--p-red-500);
}
.hint {
  color: var(--p-text-muted-color);
}
</style>
