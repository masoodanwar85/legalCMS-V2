<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import {
  cancelClosing,
  closeMatter,
  closingOf,
  explainCheck,
  getClosures,
  notesAfterReload,
  recheckClosing,
  reopenMatter,
  startClosing,
  type ClosureCheck,
  type ClosureCycle,
  type Matter,
} from '../api'

/**
 * Closing this matter: start, explain each open point, close; and reopening
 * it, with every earlier closing kept. Preparing needs matters.manage,
 * closing and reopening matters.close.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('matters.manage'))
const canDecide = computed(() => auth.can('matters.close'))

const current = ref<ReturnType<typeof closingOf>>(null)
const cycles = ref<ClosureCycle[]>([])
const notes = ref<Record<string, string>>({})
const failure = ref<string | null>(null)
const busy = ref(false)
const asking = ref<'none' | 'start' | 'cancel' | 'reopen'>('none')
const text = ref('')

async function load() {
  const matterId = props.matter.id
  try {
    const found = await getClosures(matterId)
    if (matterId !== props.matter.id) return
    const fresh = closingOf(found.current)
    const before = current.value?.id === fresh?.id ? (current.value?.checks ?? []) : []
    notes.value = notesAfterReload(before, notes.value, fresh?.checks ?? [])
    current.value = fresh
    cycles.value = found.cycles
  } catch (e) {
    failure.value = messageOf(e)
  }
}
watch(() => props.matter, load, { immediate: true })
watch(
  () => props.matter.id,
  () => (asking.value = 'none'),
)

/** `onTimeline`: the step also changed the matter or its timeline. */
async function run(step: () => Promise<unknown>, onTimeline = true) {
  busy.value = true
  failure.value = null
  try {
    await step()
    asking.value = 'none'
    if (onTimeline) emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    // After a refusal too: the checks may have been run again and changed.
    await load()
    busy.value = false
  }
}

function ask(what: typeof asking.value) {
  text.value = ''
  failure.value = null
  asking.value = what
}

const submit = () =>
  run(() => {
    if (asking.value === 'start') return startClosing(props.matter.id, text.value)
    if (asking.value === 'reopen') {
      return reopenMatter(props.matter.id, text.value, props.matter.version)
    }
    return cancelClosing(current.value?.id ?? 0, text.value)
  })

const unsaved = computed(
  () => current.value?.checks.filter((c) => (notes.value[c.checkKey] ?? '') !== c.note) ?? [],
)
const saveNotes = () =>
  run(async () => {
    const closing = current.value
    if (!closing) return
    // Each note moves the version, so the next one is made on what the last returned.
    let version = closing.version
    for (const c of unsaved.value) {
      const saved = await explainCheck(
        closing.id,
        c.checkKey,
        notes.value[c.checkKey] ?? '',
        version,
      )
      version = saved.version
    }
  }, false)
const recheck = () => run(() => recheckClosing(current.value?.id ?? 0), false)
const close = () => run(() => closeMatter(current.value?.id ?? 0, current.value?.version ?? 0))

const RESULTS = {
  clear: { label: 'Clear', severity: 'success' },
  attention: { label: 'Open', severity: 'warn' },
  confirm: { label: 'Please confirm', severity: 'info' },
} as const
const resultOf = (c: ClosureCheck) => RESULTS[c.result]
</script>

<template>
  <Card>
    <template #title>{{ matter.status === 'closed' ? 'Closed' : 'Closing' }}</template>
    <template #content>
      <template v-if="current">
        <p class="hint small">
          Started by {{ current.requestedByName }}, {{ current.createdAt.slice(0, 10) }}
        </p>
        <p class="pre"><strong>Outcome:</strong> {{ current.outcome }}</p>
        <ul class="records">
          <li v-for="c in current.checks" :key="c.checkKey">
            <div class="row">
              <Tag :value="resultOf(c).label" :severity="resultOf(c).severity" />
              <strong>{{ c.label }}</strong>
              <span class="hint">{{ c.detail }}</span>
            </div>
            <template v-if="c.result !== 'clear'">
              <InputText
                v-if="canManage"
                v-model="notes[c.checkKey]"
                class="note"
                maxlength="1000"
                placeholder="Your note"
                :aria-label="`Note on ${c.label}`"
              />
              <div v-else-if="c.note">{{ c.note }}</div>
              <div v-if="c.notedByName" class="hint small">Noted by {{ c.notedByName }}</div>
            </template>
          </li>
        </ul>
        <div v-if="asking === 'none'" class="row actions">
          <Button
            v-if="canManage"
            label="Save notes"
            size="small"
            severity="secondary"
            :disabled="!unsaved.length"
            :loading="busy"
            @click="saveNotes"
          />
          <Button
            v-if="canManage"
            label="Check again"
            size="small"
            text
            :loading="busy"
            @click="recheck"
          />
          <Button
            v-if="canDecide"
            label="Close matter"
            size="small"
            :disabled="!current.canClose || !!unsaved.length"
            :loading="busy"
            @click="close"
          />
          <Button
            v-if="canManage"
            label="Stop closing"
            size="small"
            text
            severity="secondary"
            @click="ask('cancel')"
          />
        </div>
        <p v-if="!current.canClose" class="hint small">
          Every point that is not clear needs a note before the matter can close.
        </p>
        <p v-else-if="!canDecide" class="hint small">
          Ready to close. Someone with permission to close matters must do it.
        </p>
      </template>

      <template v-else-if="asking === 'none'">
        <p v-if="matter.status !== 'closed'" class="hint">
          Closing checks for unfinished work, money and original documents first.
        </p>
        <Button
          v-if="matter.status !== 'closed' && canManage"
          label="Start closing"
          size="small"
          severity="secondary"
          outlined
          @click="ask('start')"
        />
        <Button
          v-if="matter.status === 'closed' && canDecide"
          label="Reopen matter"
          size="small"
          severity="secondary"
          outlined
          @click="ask('reopen')"
        />
      </template>

      <form v-if="asking !== 'none'" class="grid" @submit.prevent="submit">
        <label class="wide">
          {{
            asking === 'start'
              ? 'How the matter ended'
              : asking === 'reopen'
                ? 'Why it is being reopened'
                : 'Why closing is being stopped'
          }}
          <Textarea
            v-model="text"
            rows="2"
            auto-resize
            :maxlength="asking === 'start' ? 20000 : 1000"
          />
        </label>
        <div class="wide row">
          <Button
            type="submit"
            :label="
              asking === 'start'
                ? 'Run the checks'
                : asking === 'reopen'
                  ? 'Reopen matter'
                  : 'Stop closing'
            "
            size="small"
            :disabled="!text.trim()"
            :loading="busy"
          />
          <Button label="Back" size="small" text severity="secondary" @click="ask('none')" />
        </div>
      </form>

      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <details v-for="cycle in cycles" :key="cycle.cycleNumber" class="cycle">
        <summary>
          Closed {{ cycle.closedOn
          }}<template v-if="cycle.closedByName"> by {{ cycle.closedByName }}</template
          ><template v-if="cycle.reopenedOn">, reopened {{ cycle.reopenedOn }}</template>
        </summary>
        <p v-if="cycle.reopenedOn" class="pre">
          <strong>Reopened by {{ cycle.reopenedByName }}:</strong> {{ cycle.reopenedReason }}
        </p>
        <template v-if="closingOf(cycle.request)">
          <p class="pre"><strong>Outcome:</strong> {{ cycle.request.outcome }}</p>
          <ul class="records">
            <li v-for="c in cycle.request.checks" :key="c.checkKey" class="small">
              <strong>{{ c.label }}:</strong> {{ c.detail }}
              <div v-if="c.note">
                {{ c.note }} <span class="hint">({{ c.notedByName }})</span>
              </div>
            </li>
          </ul>
        </template>
        <p v-else class="hint">No closing checks were recorded.</p>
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
.note {
  width: 100%;
  margin-top: 0.35rem;
}
.actions {
  margin-top: 1rem;
}
.cycle {
  margin-top: 0.75rem;
}
</style>
