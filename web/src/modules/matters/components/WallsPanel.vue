<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { listUsers } from '@/modules/admin/api'
import type { User } from '@/api/types'
import {
  listAccess,
  putAccess,
  removeAccess,
  setRestricted,
  type Access,
  type AccessEntry,
  type Matter,
} from '../api'

/**
 * Ethical walls for one matter: who is kept out (deny), and, once the
 * matter is restricted, who is let in (allow). Shown to matters.walls only.
 */
const props = defineProps<{ matter: Matter }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()

const entries = ref<AccessEntry[]>([])
const users = ref<User[]>([])
const failure = ref<string | null>(null)
const working = ref(false)

const pick = ref<number | ''>('')
const access = ref<Access>('deny')
const reason = ref('')
const adding = ref(false)

const userOptions = computed(() =>
  users.value
    .filter((u) => u.status === 'active' && !entries.value.some((e) => e.userId === u.id))
    .map((u) => ({ label: `${u.name} (${u.email})`, value: u.id })),
)

async function load() {
  try {
    entries.value = await listAccess(props.matter.id)
    if (auth.can('users.view') && !users.value.length) {
      users.value = (await listUsers(1, 100)).items
    }
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function run(step: () => Promise<unknown>) {
  working.value = true
  failure.value = null
  try {
    await step()
    await load()
    emit('changed')
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    working.value = false
  }
}

const toggleRestricted = () =>
  run(() => setRestricted(props.matter.id, !props.matter.restricted, props.matter.version))

const add = () =>
  run(async () => {
    if (!pick.value) return
    await putAccess({
      matterId: props.matter.id,
      userId: pick.value,
      access: access.value,
      reason: reason.value,
    })
    pick.value = ''
    reason.value = ''
    adding.value = false
  })

const remove = (id: number) => run(() => removeAccess(id))

onMounted(load)
</script>

<template>
  <Card>
    <template #title>Ethical wall</template>
    <template #content>
      <p class="hint">
        <template v-if="matter.restricted">
          Restricted: only the people allowed below can see this matter.
        </template>
        <template v-else> Open to the firm, apart from anyone denied below. </template>
      </p>
      <Button
        :label="matter.restricted ? 'Lift restriction' : 'Restrict this matter'"
        :icon="matter.restricted ? 'pi pi-lock-open' : 'pi pi-lock'"
        severity="secondary"
        outlined
        size="small"
        :loading="working"
        @click="toggleRestricted"
      />

      <ul class="list">
        <li v-for="e in entries" :key="e.id">
          <Tag
            :value="e.access === 'allow' ? 'Allowed' : 'Denied'"
            :severity="e.access === 'allow' ? 'success' : 'danger'"
          />
          <strong>{{ e.userName }}</strong>
          <span v-if="e.reason" class="hint">{{ e.reason }}</span>
          <span class="hint">by {{ e.recordedBy }}, {{ e.recordedAt.slice(0, 10) }}</span>
          <Button
            icon="pi pi-times"
            text
            size="small"
            severity="danger"
            :aria-label="`Remove ${e.userName}`"
            @click="remove(e.id)"
          />
        </li>
        <li v-if="!entries.length" class="hint">Nobody listed.</li>
      </ul>

      <Button
        v-if="userOptions.length && !adding"
        label="Keep out or let in a person"
        text
        size="small"
        @click="adding = true"
      />
      <form v-if="adding" class="stack" @submit.prevent="add">
        <Select
          v-model="pick"
          :options="userOptions"
          option-label="label"
          option-value="value"
          filter
          placeholder="User"
          aria-label="User"
        />
        <Select
          v-model="access"
          :options="[
            { label: 'Deny (keep out)', value: 'deny' },
            { label: 'Allow (let in)', value: 'allow' },
          ]"
          option-label="label"
          option-value="value"
          aria-label="Access"
        />
        <InputText v-model="reason" placeholder="Reason" aria-label="Reason" />
        <div class="row">
          <Button
            type="submit"
            label="Set access"
            size="small"
            :disabled="!pick"
            :loading="working"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <Message v-if="failure" severity="error">{{ failure }}</Message>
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
  margin: 1rem 0;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.list li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
</style>
