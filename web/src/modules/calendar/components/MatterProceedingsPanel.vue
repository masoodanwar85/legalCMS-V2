<script setup lang="ts">
import { computed, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import type { Matter } from '@/modules/matters/api'
import {
  createProceeding,
  labelOf,
  listProceedings,
  whenOf,
  type Hearing,
  type Proceeding,
} from '../api'

/** Court proceedings this matter is part of, with each one's next listing. */
const props = defineProps<{ matter: Matter }>()

const auth = useAuthStore()
const router = useRouter()

const canManage = computed(() => auth.can('proceedings.manage'))
const isClosed = computed(() => props.matter.status === 'closed')

const proceedings = ref<Proceeding[]>([])
const failure = ref<string | null>(null)
const busy = ref(false)
const adding = ref(false)

async function load() {
  failure.value = null
  try {
    proceedings.value = await listProceedings(props.matter.id)
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(() => props.matter.id, load, { immediate: true })

const nextOf = (p: Proceeding): Hearing | null =>
  p.nextHearing && 'id' in p.nextHearing ? (p.nextHearing as Hearing) : null

const form = reactive({ title: '', courtName: '', fileNumber: '', registry: '' })
const errors = ref<Record<string, string>>({})

async function add() {
  busy.value = true
  errors.value = {}
  try {
    const created = await createProceeding({ ...form, matterId: props.matter.id })
    Object.assign(form, { title: '', courtName: '', fileNumber: '', registry: '' })
    adding.value = false
    router.push({ name: 'proceeding', params: { id: created.id } })
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

const open = (found: Proceeding) => router.push({ name: 'proceeding', params: { id: found.id } })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Court proceedings</span>
        <div v-if="canManage && !isClosed && !adding" class="actions">
          <Button label="Add proceeding" size="small" @click="adding = true" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="adding" class="grid" @submit.prevent="add">
        <label class="wide">
          Title
          <InputText v-model="form.title" placeholder="Smith v Jones" :invalid="!!errors.title" />
          <small v-if="errors.title" class="error">{{ errors.title }}</small>
        </label>
        <label class="wide">
          Court
          <InputText
            v-model="form.courtName"
            placeholder="Supreme Court of NSW"
            :invalid="!!errors.courtName"
          />
          <small v-if="errors.courtName" class="error">{{ errors.courtName }}</small>
        </label>
        <label>
          Registry
          <InputText v-model="form.registry" />
        </label>
        <label>
          File number
          <InputText v-model="form.fileNumber" :invalid="!!errors.fileNumber" />
          <small v-if="errors.fileNumber" class="error">{{ errors.fileNumber }}</small>
        </label>
        <div class="wide row">
          <Button type="submit" label="Add proceeding" size="small" :loading="busy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>

      <ul class="list">
        <li v-for="p in proceedings" :key="p.id" @click="open(p)">
          <i class="pi pi-building-columns" aria-hidden="true" />
          <span class="title">
            {{ p.title }}
            <span class="hint small">
              {{ [p.courtName, p.fileNumber].filter(Boolean).join(' · ') }}
              <template v-if="nextOf(p)">
                · next: {{ labelOf(nextOf(p)!.kind) }}
                {{ whenOf(nextOf(p)!.listedOn, nextOf(p)!.listedTime, nextOf(p)!.timezone) }}
              </template>
            </span>
          </span>
          <Tag v-if="p.status !== 'active'" :value="labelOf(p.status)" severity="secondary" />
        </li>
        <li v-if="!proceedings.length" class="hint">No court proceedings.</li>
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
