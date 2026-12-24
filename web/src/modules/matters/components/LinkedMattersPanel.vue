<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import {
  addRelatedMatter,
  headlineOf,
  listMatters,
  removeRelatedMatter,
  updateMatter,
  type Matter,
  type MatterHeadline,
  type MatterSummary,
} from '../api'

/** The matter this one is part of, its sub-matters and related matters. */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('matters.manage'))
const adding = ref(false)

const failure = ref<string | null>(null)
const working = ref(false)

/** One runner for the small changes: do it, then have the matter read again. */
async function change(step: () => Promise<unknown>) {
  working.value = true
  failure.value = null
  try {
    await step()
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    working.value = false
  }
}

/** The parent matter, when there is one the user may see. */
const parent = computed(() =>
  'id' in props.matter.parent ? (props.matter.parent as MatterHeadline) : null,
)
const matterLink = (id: number) => ({ name: 'matter', params: { id } })

const matterPick = ref<MatterSummary | string | null>(null)
const matterSuggestions = ref<MatterSummary[]>([])
const relatedNote = ref('')
async function searchMatters(event: AutoCompleteCompleteEvent) {
  try {
    const found = (await listMatters({ q: event.query, status: '' }, 1, 10)).items
    matterSuggestions.value = found.filter((m) => m.id !== props.matter.id)
  } catch {
    matterSuggestions.value = []
  }
}
const pickedMatter = () =>
  matterPick.value && typeof matterPick.value === 'object' ? matterPick.value : null

function reset() {
  adding.value = false
  matterPick.value = null
  relatedNote.value = ''
}
watch(() => props.matter.id, reset)

const addRelated = () =>
  change(async () => {
    const picked = pickedMatter()
    if (!picked) return
    await addRelatedMatter(props.matter.id, picked.id, relatedNote.value)
    reset()
  })
const setParent = (parentId: number) =>
  change(async () => {
    await updateMatter(props.matter.id, {
      parentMatterId: parentId,
      version: props.matter.version,
    })
    reset()
  })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Linked matters</span>
        <div v-if="canManage && !adding" class="actions">
          <Button
            label="Link a matter"
            size="small"
            severity="secondary"
            outlined
            @click="adding = true"
          />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <ul class="list">
        <li v-if="parent">
          <span class="hint">Part of</span>
          <RouterLink :to="matterLink(parent.id)">{{ headlineOf(parent) }}</RouterLink>
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            aria-label="Detach from parent"
            @click="setParent(0)"
          />
        </li>
        <li v-for="c in matter.children" :key="`c${c.id}`">
          <span class="hint">Sub-matter</span>
          <RouterLink :to="matterLink(c.id)">{{ headlineOf(c) }}</RouterLink>
        </li>
        <li v-for="r in matter.related" :key="`r${r.linkId}`">
          <span class="hint">Related</span>
          <RouterLink :to="matterLink(r.id)">{{ headlineOf(r) }}</RouterLink>
          <span v-if="r.note" class="hint">{{ r.note }}</span>
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            aria-label="Remove link"
            @click="change(() => removeRelatedMatter(r.linkId))"
          />
        </li>
        <li v-if="!parent && !matter.children.length && !matter.related.length" class="hint">
          None.
        </li>
      </ul>
      <form v-if="adding" class="stack" @submit.prevent="addRelated">
        <AutoComplete
          v-model="matterPick"
          :suggestions="matterSuggestions"
          :option-label="headlineOf"
          placeholder="Search matters"
          aria-label="Matter"
          @complete="searchMatters"
        />
        <InputText v-model="relatedNote" placeholder="Note (optional)" aria-label="Note" />
        <div class="row">
          <Button type="submit" label="Link as related" size="small" :loading="working" />
          <Button
            label="Make it the parent"
            size="small"
            severity="secondary"
            outlined
            :disabled="!pickedMatter()"
            @click="setParent(pickedMatter()?.id ?? 0)"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
    </template>
  </Card>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
}
.list {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.list li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.25rem 0.5rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  margin-top: 0.75rem;
}
.row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
</style>
