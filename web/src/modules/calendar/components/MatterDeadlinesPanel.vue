<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  DEADLINE_KINDS,
  DEFAULT_ZONE,
  SOURCE_TYPES,
  ZONE_OPTIONS,
  createDeadline,
  deadlineBadge,
  labelOf,
  listDeadlines,
  whenOf,
  type Deadline,
  type DeadlineKind,
  type SourceType,
} from '../api'

/**
 * The matter's legal deadlines. A new one needs its date and where that
 * date comes from; a second person verifies it on the deadline's page.
 */
const props = defineProps<{ matter: Matter }>()

const auth = useAuthStore()
const router = useRouter()

const canManage = computed(() => auth.can('calendar.manage'))
const isClosed = computed(() => props.matter.status === 'closed')

const deadlines = ref<Deadline[]>([])
const showAll = ref(false)
const failure = ref<string | null>(null)
const busy = ref(false)
const adding = ref(false)

async function load() {
  failure.value = null
  try {
    deadlines.value = (
      await listDeadlines(
        { matterId: props.matter.id, status: showAll.value ? 'all' : 'open' },
        1,
        100,
      )
    ).items
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.matter.id, load, { immediate: true })
watch(showAll, load)

const kindOptions = DEADLINE_KINDS.map((k) => ({ label: labelOf(k), value: k }))
const sourceOptions = SOURCE_TYPES.map((s) => ({ label: labelOf(s), value: s }))
const teamOptions = computed(() =>
  props.matter.team.map((m) => ({ label: m.name, value: m.staffId })),
)

const blank = () => ({
  title: '',
  kind: 'court' as DeadlineKind,
  dueOn: '',
  dueTime: '',
  timezone: DEFAULT_ZONE,
  sourceType: 'court_order' as SourceType,
  sourceReference: '',
  responsibleStaffId: null as number | null,
})
const form = reactive(blank())
const errors = ref<Record<string, string>>({})

async function add() {
  busy.value = true
  errors.value = {}
  try {
    const created = await createDeadline({
      matterId: props.matter.id,
      title: form.title,
      kind: form.kind,
      dueOn: form.dueOn,
      dueTime: form.dueTime,
      timezone: form.timezone,
      sourceType: form.sourceType,
      sourceReference: form.sourceReference,
      ...(form.responsibleStaffId ? { responsibleStaffId: form.responsibleStaffId } : {}),
    })
    Object.assign(form, blank())
    adding.value = false
    router.push({ name: 'deadline', params: { id: created.id } })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

const open = (found: Deadline) => router.push({ name: 'deadline', params: { id: found.id } })

defineExpose({ start: () => (adding.value = true) })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Deadlines</span>
        <div v-if="canManage && !isClosed && !adding" class="actions">
          <Button label="Add deadline" size="small" @click="adding = true" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="adding" class="grid" @submit.prevent="add">
        <label class="wide">
          What is due
          <InputText v-model="form.title" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label>
          Kind
          <Select
            v-model="form.kind"
            :options="kindOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Responsible
          <Select
            v-model="form.responsibleStaffId"
            :options="teamOptions"
            option-label="label"
            option-value="value"
            show-clear
            placeholder="Nobody"
            :invalid="!!errors.responsibleStaffId"
          />
          <small v-if="errors.responsibleStaffId" class="error">{{
            errors.responsibleStaffId
          }}</small>
        </label>
        <label>
          Due
          <InputText v-model="form.dueOn" type="date" :invalid="!!errors.dueOn" />
          <small v-if="errors.dueOn" class="error">{{ errors.dueOn }}</small>
        </label>
        <label>
          Time (optional)
          <InputText v-model="form.dueTime" type="time" :invalid="!!errors.dueTime" />
          <small v-if="errors.dueTime" class="error">{{ errors.dueTime }}</small>
        </label>
        <label>
          Time zone
          <Select
            v-model="form.timezone"
            :options="ZONE_OPTIONS"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Source
          <Select
            v-model="form.sourceType"
            :options="sourceOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label class="wide">
          Source reference
          <InputText
            v-model="form.sourceReference"
            placeholder="Order 3 of 12 March, UCPR r 14.3, clause 9.2"
            :invalid="!!errors.sourceReference"
          />
          <small v-if="errors.sourceReference" class="error">{{ errors.sourceReference }}</small>
        </label>
        <p class="wide hint small">
          Enter the date exactly as the source states it. Someone else must verify it.
        </p>
        <div class="wide row">
          <Button type="submit" label="Add deadline" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>

      <ul class="list">
        <li v-for="d in deadlines" :key="d.id" @click="open(d)">
          <i class="pi pi-flag" aria-hidden="true" />
          <span class="title">
            {{ d.title }}
            <span class="hint small">
              {{ whenOf(d.dueOn, d.dueTime, d.timezone) }} · {{ labelOf(d.sourceType) }}:
              {{ d.sourceReference }}
            </span>
          </span>
          <Tag
            v-if="deadlineBadge(d)"
            :value="deadlineBadge(d)!.label"
            :severity="deadlineBadge(d)!.severity"
          />
          <Tag v-if="d.status === 'open' && !d.verified" value="Not verified" severity="warn" />
        </li>
        <li v-if="!deadlines.length" class="hint">No {{ showAll ? '' : 'open ' }}deadlines.</li>
      </ul>
      <div class="row">
        <Button
          :label="showAll ? 'Open deadlines only' : 'Show met and vacated'"
          text
          size="small"
          @click="showAll = !showAll"
        />
      </div>
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
  margin: 0;
}
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 0.5rem;
}
.list li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.35rem 0;
  cursor: pointer;
  border-bottom: 1px solid var(--p-content-border-color);
}
.list li:hover {
  background: var(--p-content-hover-background);
}
.title {
  flex: 1;
  display: flex;
  flex-direction: column;
}
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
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
