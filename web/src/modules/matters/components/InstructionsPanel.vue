<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import { sydneyToday } from '@/modules/trust/api'
import {
  GIVEN_HOW,
  labelOf,
  listInstructions,
  recordInstruction,
  type GivenHow,
  type Instruction,
  type Matter,
} from '../api'

/**
 * What the clients told the firm to do. An instruction is never edited: a
 * changed one is recorded as new and replaces the old, which stays listed.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canRecord = computed(() => auth.can('matters.manage') && props.matter.status !== 'closed')

const instructions = ref<Instruction[]>([])
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})
const busy = ref(false)
const writing = ref(false)
const replaces = ref<Instruction | null>(null)

const wayOptions = GIVEN_HOW.map((w) => ({ label: labelOf(w), value: w }))
const form = reactive({
  clientId: 0,
  givenOn: sydneyToday(),
  givenHow: 'phone' as GivenHow,
  instruction: '',
  givenByName: '',
  authorityNote: '',
})

async function load() {
  const matterId = props.matter.id
  try {
    const found = await listInstructions(matterId)
    if (matterId === props.matter.id) instructions.value = found
  } catch (e) {
    failure.value = messageOf(e)
  }
}
watch(() => props.matter, load, { immediate: true })
watch(
  () => props.matter.id,
  () => (writing.value = false),
)

function start(old: Instruction | null) {
  errors.value = {}
  replaces.value = old
  Object.assign(form, {
    clientId: old?.clientId ?? props.matter.clients[0]?.clientId ?? 0,
    givenOn: sydneyToday(),
    givenHow: 'phone',
    instruction: old?.instruction ?? '',
    givenByName: '',
    authorityNote: '',
  })
  writing.value = true
}

async function save() {
  busy.value = true
  failure.value = null
  errors.value = {}
  try {
    await recordInstruction({
      ...form,
      matterId: props.matter.id,
      supersedesInstructionId: replaces.value?.id,
    })
    writing.value = false
    emit('changed')
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    failure.value = messageOf(e)
    await load()
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Client instructions</span>
        <div v-if="canRecord && !writing" class="actions">
          <Button label="Record instruction" size="small" @click="start(null)" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="writing" class="grid" @submit.prevent="save">
        <p v-if="replaces" class="wide hint small">
          Replaces the instruction of {{ replaces.givenOn }}, which stays on the record.
        </p>
        <label>
          Client
          <Select
            v-model="form.clientId"
            :options="matter.clients"
            option-label="name"
            option-value="clientId"
            :invalid="!!errors.clientId"
          />
          <small v-if="errors.clientId" class="error">{{ errors.clientId }}</small>
        </label>
        <label>
          Given on
          <InputText v-model="form.givenOn" type="date" :invalid="!!errors.givenOn" />
          <small v-if="errors.givenOn" class="error">{{ errors.givenOn }}</small>
        </label>
        <label>
          How
          <Select
            v-model="form.givenHow"
            :options="wayOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label class="wide">
          Instruction
          <Textarea
            v-model="form.instruction"
            rows="3"
            auto-resize
            :invalid="!!errors.instruction"
          />
          <small v-if="errors.instruction" class="error">{{ errors.instruction }}</small>
        </label>
        <label>
          Given by (if someone else spoke for the client)
          <InputText v-model="form.givenByName" maxlength="255" />
        </label>
        <label>
          Their authority to act
          <InputText v-model="form.authorityNote" maxlength="1000" />
        </label>
        <div class="wide row">
          <Button type="submit" label="Save instruction" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="writing = false" />
        </div>
      </form>

      <ul class="records">
        <li v-for="i in instructions" :key="i.id">
          <div class="row small">
            <strong>{{ i.clientName }}</strong>
            <span class="hint">{{ i.givenOn }}, {{ labelOf(i.givenHow) }}</span>
            <span v-if="i.givenByName" class="hint">through {{ i.givenByName }}</span>
            <span v-if="i.authorityNote" class="hint">({{ i.authorityNote }})</span>
            <Tag v-if="i.supersededById" value="Replaced" severity="secondary" />
            <span class="hint">recorded by {{ i.recordedByName }}</span>
            <Button
              v-if="canRecord && !writing && !i.supersededById"
              label="Replace"
              text
              size="small"
              :aria-label="`Replace the instruction of ${i.givenOn}`"
              @click="start(i)"
            />
          </div>
          <p class="pre" :class="{ hint: i.supersededById }">{{ i.instruction }}</p>
        </li>
        <li v-if="!instructions.length" class="hint">None recorded.</li>
      </ul>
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
.pre {
  white-space: pre-wrap;
  margin: 0.25rem 0;
}
.records {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(16rem, 1fr));
  gap: 0.75rem;
  margin-top: 0.75rem;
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
