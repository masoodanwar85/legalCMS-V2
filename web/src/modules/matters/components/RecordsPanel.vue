<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Textarea from 'primevue/textarea'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import {
  getMatterRecord,
  keepingText,
  placeHold,
  recordBadge,
  releaseHold,
  type LegalHold,
  type Matter,
  type MatterRecord,
} from '../api'

/**
 * How long this file is kept, and its legal holds. Placing a hold needs
 * matters.manage, releasing one matters.holds.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const record = ref<MatterRecord | null>(null)
const failure = ref<string | null>(null)
const busy = ref(false)
const placing = ref(false)
const releasing = ref<LegalHold | null>(null)
const reason = ref('')

const active = computed(() => record.value?.holds.filter((h) => !h.releasedAt) ?? [])
const released = computed(() => record.value?.holds.filter((h) => h.releasedAt) ?? [])

async function load() {
  const matterId = props.matter.id
  try {
    const found = await getMatterRecord(matterId)
    if (matterId === props.matter.id) record.value = found
  } catch (e) {
    failure.value = messageOf(e)
  }
}

function ask(hold: LegalHold | null) {
  failure.value = null
  reason.value = ''
  releasing.value = hold
  placing.value = !hold
}
function back() {
  placing.value = false
  releasing.value = null
}

// The matter is read again after every change.
watch(() => props.matter, load, { immediate: true })
watch(() => props.matter.id, back)

async function submit() {
  busy.value = true
  failure.value = null
  try {
    if (releasing.value) {
      await releaseHold(releasing.value.id, reason.value, releasing.value.version)
    } else {
      await placeHold(props.matter.id, reason.value)
    }
    back()
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
    await load()
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Card>
    <template #title>Keeping this file</template>
    <template #content>
      <template v-if="record">
        <div class="row">
          <Tag
            :value="recordBadge(record.state).label"
            :severity="recordBadge(record.state).severity"
          />
          <span>{{ keepingText(record) }}</span>
        </div>
        <p v-if="record.source && matter.status === 'closed'" class="hint small">
          Period from: {{ record.source }}
        </p>

        <ul v-if="active.length" class="records">
          <li v-for="h in active" :key="h.id">
            <div class="pre">{{ h.reason }}</div>
            <div class="hint small">
              Placed by {{ h.placedByName }}, {{ h.createdAt.slice(0, 10) }}
              <Button
                v-if="auth.can('matters.holds')"
                label="Release"
                text
                size="small"
                :aria-label="`Release the legal hold: ${h.reason}`"
                @click="ask(h)"
              />
            </div>
          </li>
        </ul>
      </template>

      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <Button
        v-if="auth.can('matters.manage') && !placing && !releasing"
        label="Place a legal hold"
        icon="pi pi-lock"
        text
        size="small"
        @click="ask(null)"
      />

      <form v-if="placing || releasing" class="form" @submit.prevent="submit">
        <label>
          {{
            releasing
              ? `Why this hold is being released: ${releasing.reason}`
              : 'Why these records must be kept'
          }}
          <Textarea v-model="reason" rows="2" auto-resize maxlength="1000" />
        </label>
        <div class="row">
          <Button
            type="submit"
            :label="releasing ? 'Release hold' : 'Place hold'"
            size="small"
            :disabled="!reason.trim()"
            :loading="busy"
          />
          <Button label="Back" size="small" text severity="secondary" @click="back" />
        </div>
      </form>

      <details v-if="released.length" class="past">
        <summary>Released holds ({{ released.length }})</summary>
        <ul class="records">
          <li v-for="h in released" :key="h.id" class="small">
            <div class="pre">{{ h.reason }}</div>
            <div class="hint">
              Placed by {{ h.placedByName }}, {{ h.createdAt.slice(0, 10) }}. Released by
              {{ h.releasedByName }}, {{ h.releasedAt.slice(0, 10) }}: {{ h.releaseReason }}
            </div>
          </li>
        </ul>
      </details>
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
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.records {
  list-style: none;
  padding: 0;
  margin: 0.75rem 0;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}
.form,
.form label {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.past {
  margin-top: 0.75rem;
}
</style>
