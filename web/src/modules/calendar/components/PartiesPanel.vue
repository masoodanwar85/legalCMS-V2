<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Select from 'primevue/select'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import AutoComplete from 'primevue/autocomplete'
import { useAuthStore } from '@/stores/auth'
import { useChanges } from '../useChanges'
import { pickedId, useContactSearch, type ContactPick } from '../useContactSearch'
import {
  PARTY_ROLES,
  addParty,
  labelOf,
  removeParty,
  type PartyRole,
  type Proceeding,
} from '../api'

/** Who the case is between, and who represents each. */
const props = defineProps<{ proceeding: Proceeding; reload: () => Promise<void> }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('proceedings.manage'))
const { clear, busy, failure, run, confirmRemove } = useChanges(() => props.reload())
const { matches, find } = useContactSearch()

const roleOptions = PARTY_ROLES.map((value) => ({ label: labelOf(value), value }))

const adding = ref(false)
const form = reactive({
  contact: null as ContactPick,
  role: 'plaintiff' as PartyRole,
  representedBy: null as ContactPick,
  isOurClient: false,
})
/** A name typed but not chosen would otherwise be dropped without a word. */
const ready = computed(
  () => !!pickedId(form.contact) && (!form.representedBy || !!pickedId(form.representedBy)),
)

function start() {
  clear()
  Object.assign(form, { contact: null, role: 'plaintiff', representedBy: null, isOurClient: false })
  adding.value = true
}

async function add() {
  const contactId = pickedId(form.contact)
  const representedById = pickedId(form.representedBy)
  if (!contactId) return
  const input = {
    proceedingId: props.proceeding.id,
    contactId,
    role: form.role,
    isOurClient: form.isOurClient,
    ...(representedById ? { representedById } : {}),
  }
  if (await run(() => addParty(input))) adding.value = false
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Parties</span>
        <div v-if="canManage && !adding" class="actions">
          <Button label="Add party" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
      <form v-if="adding" class="grid" @submit.prevent="add">
        <label>
          Party
          <AutoComplete
            v-model="form.contact"
            :suggestions="matches"
            option-label="displayName"
            fluid
            placeholder="Find a contact"
            @complete="find"
          />
        </label>
        <label>
          Role
          <Select
            v-model="form.role"
            :options="roleOptions"
            option-label="label"
            option-value="value"
          />
        </label>
        <label>
          Represented by
          <AutoComplete
            v-model="form.representedBy"
            :suggestions="matches"
            option-label="displayName"
            fluid
            placeholder="Find a contact (optional)"
            @complete="find"
          />
        </label>
        <label class="check">
          <Checkbox v-model="form.isOurClient" binary />
          <span>Our client</span>
        </label>
        <div class="wide row">
          <Button type="submit" label="Add" size="small" :loading="busy" :disabled="!ready" />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <ul class="list">
        <li v-for="p in proceeding.participants ?? []" :key="p.id">
          <span class="grow">
            <strong>{{ p.name }}</strong>
            <span class="hint small">
              {{ labelOf(p.role)
              }}<template v-if="p.representedBy"> · represented by {{ p.representedBy }}</template>
            </span>
          </span>
          <Tag v-if="p.isOurClient" value="Our client" severity="info" />
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            size="small"
            severity="secondary"
            aria-label="Remove party"
            @click="confirmRemove(p.name, () => removeParty(p.id))"
          />
        </li>
        <li v-if="!(proceeding.participants ?? []).length" class="hint">No parties yet.</li>
      </ul>
    </template>
  </Card>
</template>

<style scoped src="../proceeding.css"></style>
