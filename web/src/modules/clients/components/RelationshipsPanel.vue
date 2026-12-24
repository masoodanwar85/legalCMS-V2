<script setup lang="ts">
import { computed, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import {
  RELATIONSHIPS,
  createRelationship,
  deleteRelationship,
  describeRelationship,
  labelOfRelationship,
  listContacts,
  type Contact,
  type ContactSummary,
} from '../api'

/** How this contact is connected to others, read as a sentence. */
const props = defineProps<{ contact: Contact }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const toast = useToast()
const canManage = computed(() => auth.can('contacts.manage'))

const adding = ref(false)
function start() {
  relatedPick.value = null
  relationshipDescription.value = ''
  relationshipError.value = null
  adding.value = true
}

const relationshipOptions = RELATIONSHIPS.map((value) => ({
  value,
  label: labelOfRelationship(value),
}))
const relatedPick = ref<ContactSummary | null>(null)
const relatedSuggestions = ref<ContactSummary[]>([])
const relationship = ref<string>('spouse')
const relationshipDescription = ref('')
const relationshipError = ref<string | null>(null)

async function searchRelated(event: AutoCompleteCompleteEvent) {
  try {
    const result = await listContacts({ q: event.query, status: 'active' }, 1, 10)
    relatedSuggestions.value = result.items.filter((c) => c.id !== props.contact.id)
  } catch {
    relatedSuggestions.value = []
  }
}

async function addRelationship() {
  if (!relatedPick.value || typeof relatedPick.value !== 'object') return
  relationshipError.value = null
  try {
    await createRelationship({
      contactId: props.contact.id,
      relatedContactId: relatedPick.value.id,
      relationship: relationship.value,
      description: relationshipDescription.value,
    })
    adding.value = false
    emit('changed')
  } catch (e) {
    relationshipError.value = messageOf(e)
  }
}

async function removeRelationship(id: number) {
  try {
    await deleteRelationship(id)
    emit('changed')
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not removed', detail: messageOf(e), life: 6000 })
  }
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Relationships</span>
        <div v-if="canManage && !adding" class="actions">
          <Button
            label="Add relationship"
            size="small"
            severity="secondary"
            outlined
            @click="start"
          />
        </div>
      </div>
    </template>
    <template #content>
      <form v-if="adding" class="field" @submit.prevent="addRelationship">
        <label for="rel-kind">{{ contact.displayName }} is</label>
        <Select
          v-model="relationship"
          input-id="rel-kind"
          :options="relationshipOptions"
          option-label="label"
          option-value="value"
        />
        <InputText
          v-if="relationship === 'other'"
          v-model="relationshipDescription"
          placeholder="Describe it"
          aria-label="Description"
        />
        <label for="rel-contact">of</label>
        <AutoComplete
          v-model="relatedPick"
          input-id="rel-contact"
          :suggestions="relatedSuggestions"
          option-label="displayName"
          placeholder="Search contacts"
          fluid
          @complete="searchRelated"
        />
        <Message v-if="relationshipError" severity="error">{{ relationshipError }}</Message>
        <div class="row">
          <Button
            type="submit"
            label="Add"
            size="small"
            :disabled="!relatedPick || typeof relatedPick !== 'object'"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <ul class="relationships">
        <li v-for="rel in contact.relationships" :key="rel.id">
          <RouterLink
            :to="{
              name: 'contact',
              params: {
                id: rel.contactId === contact.id ? rel.relatedContactId : rel.contactId,
              },
            }"
            >{{ describeRelationship(rel, contact.id) }}</RouterLink
          >
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            rounded
            size="small"
            severity="danger"
            aria-label="Remove relationship"
            @click="removeRelationship(rel.id)"
          />
        </li>
        <li v-if="!contact.relationships.length" class="hint">None recorded.</li>
      </ul>
    </template>
  </Card>
</template>

<style scoped>
.field {
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
  margin-bottom: 1rem;
}
.field label {
  font-weight: 500;
}
.row {
  display: flex;
  gap: 0.5rem;
  margin-top: 0.25rem;
}
.relationships {
  list-style: none;
  padding: 0;
  margin: 0;
}
.relationships li {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
.hint {
  color: var(--p-text-muted-color);
}
</style>
