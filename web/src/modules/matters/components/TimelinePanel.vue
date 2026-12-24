<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { addNote, labelOf, listTimeline, type Matter, type TimelineEntry } from '../api'

/** What happened on the matter and when, with the notes people added. */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('matters.manage'))

const PAGE = 20
const timeline = ref<TimelineEntry[]>([])
const total = ref(0)
const failure = ref<string | null>(null)

const writing = ref(false)
const busy = ref(false)
const note = reactive({ summary: '', body: '' })

// The matter comes with its newest entries, and is read again after every change.
watch(
  () => props.matter,
  (found) => {
    timeline.value = [...found.timeline]
    total.value = found.timeline.length
  },
  { immediate: true },
)
watch(
  () => props.matter.id,
  () => {
    writing.value = false
    failure.value = null
    Object.assign(note, { summary: '', body: '' })
  },
)

async function saveNote() {
  busy.value = true
  failure.value = null
  try {
    await addNote(props.matter.id, note.summary, note.body)
    Object.assign(note, { summary: '', body: '' })
    writing.value = false
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

async function more() {
  failure.value = null
  try {
    const next = await listTimeline(
      props.matter.id,
      Math.floor(timeline.value.length / PAGE) + 1,
      PAGE,
    )
    const seen = new Set(timeline.value.map((t) => t.id))
    timeline.value.push(...next.items.filter((t) => !seen.has(t.id)))
    total.value = next.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  }
}
const hasMore = computed(
  () => timeline.value.length >= PAGE && timeline.value.length < Math.max(total.value, PAGE + 1),
)

const start = () => (writing.value = canManage.value)
defineExpose({ start })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Timeline</span>
        <div v-if="canManage && !writing" class="actions">
          <Button label="Add a note" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="writing" class="stack" @submit.prevent="saveNote">
        <InputText v-model="note.summary" placeholder="Note" aria-label="Note" />
        <Textarea
          v-model="note.body"
          rows="2"
          auto-resize
          placeholder="More detail (optional)"
          aria-label="More detail (optional)"
        />
        <div class="row">
          <Button
            type="submit"
            label="Add note"
            size="small"
            :disabled="!note.summary.trim()"
            :loading="busy"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="writing = false" />
        </div>
      </form>

      <ul>
        <li v-for="t in timeline" :key="t.id">
          <div class="when">
            {{ t.occurredAt.slice(0, 16).replace('T', ' ') }}
            <Tag :value="labelOf(t.kind)" severity="secondary" />
          </div>
          <div>
            <strong>{{ t.summary }}</strong>
            <span class="hint"> · {{ t.userName }}</span>
          </div>
          <div v-if="t.body" class="body">{{ t.body }}</div>
        </li>
      </ul>
      <Button v-if="hasMore" label="Show older entries" text size="small" @click="more" />
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-bottom: 1rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
ul {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}
.when {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  font-size: 0.85rem;
  color: var(--p-text-muted-color);
}
.body {
  white-space: pre-wrap;
}
</style>
