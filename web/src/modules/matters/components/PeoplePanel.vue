<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { listStaff, type StaffMember } from '@/modules/admin/api'
import { listClients, listContacts, type Client, type ContactSummary } from '@/modules/clients/api'
import {
  PARTICIPANT_ROLES,
  TEAM_ROLES,
  addMatterClient,
  addParticipant,
  addTeamMember,
  changeTeamRole,
  labelOf,
  removeMatterClient,
  removeParticipant,
  removeTeamMember,
  type Matter,
  type ParticipantRole,
  type TeamRole,
} from '../api'

/**
 * Everyone on the matter: its clients, the firm's team and other people. Add
 * person opens a form; Edit shows the roles and crosses that change the list.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('matters.manage'))
const editing = ref(false)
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

const option = <T extends string>(value: T) => ({ label: labelOf(value), value })
const teamRoleOptions = TEAM_ROLES.map(option)
const participantRoleOptions = PARTICIPANT_ROLES.map(option)

// ---- adding ----------------------------------------------------------------------------

type Kind = 'client' | 'team' | 'other'
const kind = ref<Kind>('other')
/** Only what this user could look up. */
const kinds = computed(() =>
  [
    { label: 'Client', value: 'client' as Kind, permission: 'clients.view' },
    { label: 'Team member', value: 'team' as Kind, permission: 'staff.view' },
    { label: 'Other person', value: 'other' as Kind, permission: 'contacts.view' },
  ].filter((k) => auth.can(k.permission)),
)

const staff = ref<StaffMember[]>([])
const staffOptions = computed(() =>
  staff.value
    .filter((s) => s.status === 'active' && !props.matter.team.some((t) => t.staffId === s.id))
    .map((s) => ({ label: s.displayName, value: s.id })),
)

const clientPick = ref<Client | string | null>(null)
const clientSuggestions = ref<Client[]>([])
const clientLabel = (c: Client) => `${c.contactName ?? ''} (${c.clientNumber})`
async function searchClients(event: AutoCompleteCompleteEvent) {
  try {
    clientSuggestions.value = (await listClients({ q: event.query, status: 'active' }, 1, 10)).items
  } catch {
    clientSuggestions.value = []
  }
}

const teamPick = ref<number | ''>('')
const teamRole = ref<TeamRole>('lawyer')

const contactPick = ref<ContactSummary | string | null>(null)
const contactSuggestions = ref<ContactSummary[]>([])
const participantRole = ref<ParticipantRole>('other_party')
const participantReference = ref('')
async function searchContacts(event: AutoCompleteCompleteEvent) {
  try {
    contactSuggestions.value = (
      await listContacts({ q: event.query, status: 'active' }, 1, 10)
    ).items
  } catch {
    contactSuggestions.value = []
  }
}

function clear() {
  clientPick.value = null
  teamPick.value = ''
  contactPick.value = null
  participantReference.value = ''
}
async function start() {
  clear()
  editing.value = false
  kind.value = kinds.value.at(-1)?.value ?? 'other'
  adding.value = true
  if (!staff.value.length && auth.can('staff.view')) {
    try {
      staff.value = (await listStaff(1, 100)).items
    } catch (e) {
      failure.value = messageOf(e)
    }
  }
}
function close() {
  adding.value = false
  editing.value = false
  clear()
}
watch(() => props.matter.id, close)

/** Something chosen from the list, not just typed. */
const ready = computed(() => {
  if (kind.value === 'team') return teamPick.value !== ''
  const pick = kind.value === 'client' ? clientPick.value : contactPick.value
  return pick !== null && typeof pick === 'object'
})

const add = () =>
  change(async () => {
    if (kind.value === 'client') {
      if (!clientPick.value || typeof clientPick.value !== 'object') return
      await addMatterClient(props.matter.id, clientPick.value.id)
    } else if (kind.value === 'team') {
      if (!teamPick.value) return
      await addTeamMember(props.matter.id, teamPick.value, teamRole.value)
    } else {
      if (!contactPick.value || typeof contactPick.value !== 'object') return
      await addParticipant({
        matterId: props.matter.id,
        contactId: contactPick.value.id,
        role: participantRole.value,
        reference: participantReference.value,
      })
    }
    close()
  })
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>People</span>
        <div v-if="canManage && !adding" class="actions">
          <Button
            :label="editing ? 'Done' : 'Edit'"
            size="small"
            severity="secondary"
            outlined
            @click="editing = !editing"
          />
          <Button v-if="kinds.length && !editing" label="Add person" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <form v-if="adding" class="stack" @submit.prevent="add">
        <Select
          v-model="kind"
          :options="kinds"
          option-label="label"
          option-value="value"
          aria-label="Who to add"
        />
        <AutoComplete
          v-if="kind === 'client'"
          v-model="clientPick"
          :suggestions="clientSuggestions"
          :option-label="clientLabel"
          fluid
          placeholder="Search clients"
          aria-label="Client"
          @complete="searchClients"
        />
        <template v-else-if="kind === 'team'">
          <Select
            v-model="teamPick"
            :options="staffOptions"
            option-label="label"
            option-value="value"
            filter
            placeholder="Staff member"
            aria-label="Staff member"
          />
          <Select
            v-model="teamRole"
            :options="teamRoleOptions"
            option-label="label"
            option-value="value"
            aria-label="Role"
          />
        </template>
        <template v-else>
          <AutoComplete
            v-model="contactPick"
            :suggestions="contactSuggestions"
            option-label="displayName"
            fluid
            placeholder="Search contacts"
            aria-label="Contact"
            @complete="searchContacts"
          />
          <Select
            v-model="participantRole"
            :options="participantRoleOptions"
            option-label="label"
            option-value="value"
            aria-label="Role"
          />
          <InputText
            v-model="participantReference"
            placeholder="Their reference (optional)"
            aria-label="Their reference (optional)"
          />
        </template>
        <div class="row">
          <Button type="submit" label="Add" size="small" :disabled="!ready" :loading="working" />
          <Button label="Cancel" size="small" text severity="secondary" @click="close" />
        </div>
      </form>

      <h3>Clients</h3>
      <ul class="list">
        <li v-for="c in matter.clients" :key="c.id">
          <RouterLink :to="{ name: 'contact', params: { id: c.contactId } }">{{
            c.name
          }}</RouterLink>
          <span class="hint">{{ c.clientNumber }}</span>
          <Tag v-if="c.isPrimary" value="Primary" severity="info" />
          <Button
            v-if="editing && matter.clients.length > 1"
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            :aria-label="`Remove ${c.name}`"
            @click="change(() => removeMatterClient(c.id))"
          />
        </li>
      </ul>

      <h3>Team</h3>
      <ul class="list">
        <li v-for="t in matter.team" :key="t.id">
          <strong>{{ t.name }}</strong>
          <Select
            v-if="editing"
            :model-value="t.role"
            :options="teamRoleOptions"
            option-label="label"
            option-value="value"
            size="small"
            :aria-label="`Role of ${t.name}`"
            @update:model-value="(role: TeamRole) => change(() => changeTeamRole(t.id, role))"
          />
          <span v-else class="hint">{{ labelOf(t.role) }}</span>
          <Button
            v-if="editing"
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            :aria-label="`Remove ${t.name}`"
            @click="change(() => removeTeamMember(t.id))"
          />
        </li>
        <li v-if="!matter.team.length" class="hint">Nobody yet.</li>
      </ul>

      <h3>Other people</h3>
      <ul class="list">
        <li v-for="p in matter.participants" :key="p.id">
          <RouterLink :to="{ name: 'contact', params: { id: p.contactId } }">{{
            p.name
          }}</RouterLink>
          <span class="hint">{{ labelOf(p.role) }}</span>
          <span v-if="p.reference" class="hint">ref {{ p.reference }}</span>
          <Button
            v-if="editing"
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            :aria-label="`Remove ${p.name}`"
            @click="change(() => removeParticipant(p.id))"
          />
        </li>
        <li v-if="!matter.participants.length" class="hint">None.</li>
      </ul>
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
}
.row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
h3 {
  margin: 1rem 0 0.5rem;
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--p-text-muted-color);
}
</style>
