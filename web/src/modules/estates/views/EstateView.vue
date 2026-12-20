<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import EstateAccount from '../components/EstateAccount.vue'
import EstateAssets from '../components/EstateAssets.vue'
import EstateBeneficiaries from '../components/EstateBeneficiaries.vue'
import EstateProbate from '../components/EstateProbate.vue'
import FormDialog from '../components/FormDialog.vue'
import { estateForm, linkForm, unlinkForm } from '../estateForms'
import { willLabel, type FormSpec } from '../forms'
import { getEstate, getWill, type Estate } from '../api'

/**
 * One estate, with everything on it. Each card asks for a form; this page
 * shows it and reads the estate again when it is saved.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('estates.manage'))

const estate = ref<Estate | null>(null)
const willName = ref('')
const failure = ref<string | null>(null)
const form = ref<FormSpec | null>(null)

const willText = computed(() => {
  const now = estate.value
  if (now?.willBasis === 'will')
    return now.willDated ? `There is a will dated ${now.willDated}.` : 'There is a will.'
  return now?.willBasis === 'no_will'
    ? 'There is no will.'
    : 'It is not known whether there is a will.'
})

async function load() {
  const id = Number(props.id)
  try {
    const found = await getEstate(id)
    const name = found.willId ? willLabel(await getWill(found.willId)) : ''
    if (id !== Number(props.id)) return
    estate.value = found
    willName.value = name
  } catch (e) {
    failure.value = messageOf(e)
  }
}
watch(
  () => props.id,
  () => {
    estate.value = null
    failure.value = null
    load()
  },
  { immediate: true },
)

function saved() {
  failure.value = null
  load()
}
async function stale() {
  await load()
  failure.value = 'Someone else changed this estate. It has been reloaded; try again.'
}
</script>

<template>
  <div class="page">
    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <template v-if="estate">
      <h1>Estate of {{ estate.deceasedName }}</h1>

      <Card>
        <template #content>
          <p>
            Died {{ estate.dateOfDeath
            }}<template v-if="estate.lastAddress">, of {{ estate.lastAddress }}</template
            >.
            {{ willText }}
            <RouterLink v-if="estate.willId" :to="{ name: 'will', params: { id: estate.willId } }">
              {{ willName }}
            </RouterLink>
          </p>
          <p v-if="estate.note" class="long">{{ estate.note }}</p>
          <div v-for="m in estate.matters" :key="m.id">
            <RouterLink :to="{ name: 'matter', params: { id: m.id } }">
              {{ m.matterNumber }}
            </RouterLink>
            {{ m.title }}
            <Button
              v-if="canManage && estate.matters.length > 1"
              label="Unlink"
              size="small"
              text
              severity="secondary"
              @click="form = unlinkForm(estate, m)"
            />
          </div>
          <div v-if="canManage" class="row">
            <Button
              label="Change"
              icon="pi pi-pencil"
              text
              @click="form = estateForm(estate, willName)"
            />
            <Button
              label="Link another matter"
              icon="pi pi-link"
              text
              @click="form = linkForm(estate)"
            />
          </div>
        </template>
      </Card>

      <EstateProbate :estate="estate" @form="form = $event" />
      <EstateAssets :estate="estate" @form="form = $event" />
      <EstateBeneficiaries :estate="estate" @form="form = $event" />
      <EstateAccount :estate="estate" @form="form = $event" />
    </template>

    <FormDialog v-model="form" @done="saved" @stale="stale" />
  </div>
</template>

<style scoped>
.page {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.long {
  white-space: pre-wrap;
}
.row {
  display: flex;
  margin-top: 0.5rem;
}
</style>
