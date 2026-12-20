<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Message from 'primevue/message'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { labelOf } from '@/modules/billing/api'
import type { Matter } from '@/modules/matters/api'
import FormDialog from './FormDialog.vue'
import { receiveForm, releaseForm } from '../custody'
import { newEstateForm } from '../estateForms'
import type { FormSpec } from '../forms'
import {
  createWill,
  listCustody,
  listEstates,
  listWills,
  type CustodyRecord,
  type EstateSummary,
  type WillSummary,
} from '../api'

/** The wills, originals in safe custody and the estate of one matter, and where each is started. */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const router = useRouter()
const canManage = computed(() => auth.can('estates.manage'))
const isOpen = computed(() => props.matter.status !== 'closed')

const wills = ref<WillSummary[]>([])
const records = ref<CustodyRecord[]>([])
const estate = ref<EstateSummary | null>(null)
const failure = ref<string | null>(null)
const form = ref<FormSpec | null>(null)

async function load() {
  const matterId = props.matter.id
  failure.value = null
  try {
    const [foundWills, foundRecords, foundEstates] = await Promise.all([
      listWills({ matterId }, 1, 100),
      listCustody({ matterId }, 1, 100),
      listEstates({ matterId }, 1, 1),
    ])
    if (matterId !== props.matter.id) return
    wills.value = foundWills.items
    records.value = foundRecords.items
    estate.value = foundEstates.items[0] ?? null
  } catch (e) {
    failure.value = messageOf(e)
  }
}
watch(() => props.matter, load, { immediate: true })

const newWill = (): FormSpec => ({
  title: 'Prepare a will',
  intro: 'One will for each person. Two spouses need two wills.',
  fields: [
    {
      name: 'clientId',
      label: 'Whose will',
      kind: 'choice',
      choices: props.matter.clients
        .filter((c) => c.kind === 'individual')
        .map((c) => ({ label: c.name, value: c.clientId })),
      hint: 'A person who is a client of this matter.',
    },
    {
      name: 'kind',
      label: 'Kind',
      kind: 'choice',
      choices: [
        { label: 'Will', value: 'will' },
        { label: 'Codicil', value: 'codicil' },
      ],
    },
  ],
  values: { kind: 'will', clientId: props.matter.clients.find((c) => c.isPrimary)?.clientId },
  submitLabel: 'Start',
  save: async (input) => {
    const made = await createWill({
      matterId: props.matter.id,
      clientId: Number(input.clientId ?? 0),
      kind: String(input.kind),
    })
    router.push({ name: 'will', params: { id: made.id } })
  },
})
const newEstate = () =>
  newEstateForm(props.matter.id, (made) => router.push({ name: 'estate', params: { id: made.id } }))
const receive = () =>
  receiveForm(
    props.matter.id,
    props.matter.clients.find((c) => c.isPrimary)?.name ?? '',
    wills.value.filter((w) => w.status === 'signed'),
  )
</script>

<template>
  <Card>
    <template #title>Wills and estate</template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <div v-for="w in wills" :key="w.id" class="entry">
        <RouterLink :to="{ name: 'will', params: { id: w.id } }">
          {{ labelOf(w.kind) }} of {{ w.testatorName }}
        </RouterLink>
        <Tag
          :value="labelOf(w.status)"
          :severity="w.status === 'signed' ? 'success' : 'secondary'"
        />
        <span class="hint">{{ w.signedOn }}</span>
      </div>

      <div v-for="r in records" :key="r.id" class="entry">
        {{ r.description }}
        <span class="hint">
          {{
            r.status === 'held'
              ? `in safe custody: ${r.location}`
              : `released ${r.releasedOn} to ${r.releasedTo}`
          }}
        </span>
        <Button
          v-if="canManage && r.status === 'held'"
          label="Release"
          size="small"
          text
          @click="form = releaseForm(r)"
        />
      </div>

      <div v-if="estate" class="entry">
        <RouterLink :to="{ name: 'estate', params: { id: estate.id } }">
          Estate of {{ estate.deceasedName }}
        </RouterLink>
        <span class="hint">died {{ estate.dateOfDeath }}</span>
      </div>

      <div v-if="canManage && isOpen" class="row">
        <Button label="Prepare a will" icon="pi pi-plus" text @click="form = newWill()" />
        <Button label="Take into safe custody" icon="pi pi-plus" text @click="form = receive()" />
        <Button
          v-if="!estate"
          label="Start an estate"
          icon="pi pi-plus"
          text
          @click="form = newEstate()"
        />
      </div>
      <p v-else-if="!wills.length && !records.length && !estate" class="hint">
        No wills, originals or estate on this matter.
      </p>

      <FormDialog v-model="form" @done="emit('changed')" @stale="emit('changed')" />
    </template>
  </Card>
</template>

<style scoped>
.entry {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  padding: 0.25rem 0;
}
.hint {
  color: var(--p-text-muted-color);
}
.row {
  display: flex;
  flex-wrap: wrap;
}
</style>
