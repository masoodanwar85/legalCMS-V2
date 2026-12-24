<script setup lang="ts">
import { computed } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import { useAuthStore } from '@/stores/auth'
import { INDIVIDUAL_FIELDS, type Address, type Contact } from '../api'

/** Who the contact is and how to reach them, as plain text. */
const props = defineProps<{ contact: Contact }>()
const emit = defineEmits<{ edit: [] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('contacts.manage'))

const sentence = (word: string) => word.charAt(0).toUpperCase() + word.slice(1)

/** Only what has been filled in. */
const facts = computed(() => {
  const { individual, organisation, aliases, previousNames } = props.contact
  const found = individual
    ? INDIVIDUAL_FIELDS.map((f) => ({ label: f.label, value: individual[f.key] }))
    : organisation
      ? [
          { label: 'Legal name', value: organisation.legalName },
          { label: 'Trading name', value: organisation.tradingName },
          { label: 'Type', value: sentence(organisation.organisationType) },
          { label: 'ABN', value: organisation.abn },
          { label: 'ACN', value: organisation.acn },
        ]
      : []
  return [
    ...found,
    { label: 'Also known as', value: aliases.join(', ') },
    { label: 'Formerly', value: previousNames.join(', ') },
  ].filter((fact) => fact.value)
})

const oneLine = (a: Address) =>
  [a.line1, a.line2, [a.suburb, a.state, a.postcode].filter(Boolean).join(' '), a.country]
    .filter(Boolean)
    .join(', ')

const kindOf = (entry: { kind: string; isPrimary: boolean }) =>
  sentence(entry.kind) + (entry.isPrimary ? ', primary' : '')

const reachable = computed(
  () => props.contact.addresses.length + props.contact.emails.length + props.contact.phones.length,
)
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Details</span>
        <div v-if="canManage" class="actions">
          <Button label="Edit" size="small" severity="secondary" outlined @click="emit('edit')" />
        </div>
      </div>
    </template>
    <template #content>
      <dl>
        <div v-for="fact in facts" :key="fact.label">
          <dt>{{ fact.label }}</dt>
          <dd>{{ fact.value }}</dd>
        </div>
      </dl>

      <h3>Address, email and phone</h3>
      <ul>
        <li v-for="(p, i) in contact.phones" :key="`p${i}`">
          <a :href="`tel:${p.number.replace(/[^\d+]/g, '')}`">{{ p.number }}</a>
          <span class="hint">{{ kindOf(p) }}</span>
        </li>
        <li v-for="(e, i) in contact.emails" :key="`e${i}`">
          <a :href="`mailto:${e.email}`">{{ e.email }}</a>
          <span class="hint">{{ kindOf(e) }}</span>
        </li>
        <li v-for="(a, i) in contact.addresses" :key="`a${i}`">
          {{ oneLine(a) }}
          <span class="hint">{{ kindOf(a) }}</span>
        </li>
        <li v-if="!reachable" class="hint">None recorded.</li>
      </ul>

      <template v-if="contact.notes">
        <h3>Notes</h3>
        <p class="notes">{{ contact.notes }}</p>
      </template>

      <p v-for="merged in contact.mergedFrom" :key="merged.mergedAt" class="hint">
        Merged in: {{ merged.name
        }}<template v-if="merged.clientNumber"> (client {{ merged.clientNumber }})</template>, by
        {{ merged.mergedBy }} on
        {{ new Date(merged.mergedAt).toLocaleDateString('en-AU', { dateStyle: 'medium' }) }}
      </p>
    </template>
  </Card>
</template>

<style scoped>
dl {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(12rem, 100%), 1fr));
  gap: 1rem;
  margin: 0;
}
dt,
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
dd {
  margin: 0.125rem 0 0;
  font-weight: 500;
}
h3 {
  margin: 1.25rem 0 0.5rem;
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--p-text-muted-color);
}
ul {
  list-style: none;
  padding: 0;
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
li {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 0.25rem 0.5rem;
  overflow-wrap: anywhere;
}
.notes {
  white-space: pre-wrap;
  margin: 0;
}
</style>
