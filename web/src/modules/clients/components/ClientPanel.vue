<script setup lang="ts">
import { computed, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Tag from 'primevue/tag'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { createClient, updateClient, type Contact } from '../api'

/** Whether the firm acts for this contact, and under which number. */
const props = defineProps<{ contact: Contact }>()
const emit = defineEmits<{ changed: [] }>()

const auth = useAuthStore()
const toast = useToast()
const canManage = computed(() => auth.can('clients.manage'))

const opening = ref(false)
const clientNumber = ref('')
const clientBusy = ref(false)

function start() {
  clientNumber.value = ''
  opening.value = true
}

async function makeClient() {
  clientBusy.value = true
  try {
    const created = await createClient({
      contactId: props.contact.id,
      clientNumber: clientNumber.value.trim() || undefined,
    })
    toast.add({
      severity: 'success',
      summary: 'Client opened',
      detail: created.clientNumber,
      life: 3000,
    })
    opening.value = false
    emit('changed')
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not opened', detail: messageOf(e), life: 6000 })
  } finally {
    clientBusy.value = false
  }
}

async function setClientStatus(next: 'active' | 'former') {
  const id = props.contact.client.id
  if (!id) return
  clientBusy.value = true
  try {
    await updateClient(id, { status: next })
    emit('changed')
  } catch (e) {
    toast.add({ severity: 'error', summary: 'Not changed', detail: messageOf(e), life: 6000 })
  } finally {
    clientBusy.value = false
  }
}
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Client</span>
        <div v-if="canManage && !opening" class="actions">
          <Button
            v-if="!contact.client.id"
            label="Make client"
            size="small"
            :disabled="contact.status === 'archived'"
            @click="start"
          />
          <Button
            v-else
            :label="
              contact.client.status === 'active' ? 'Mark former client' : 'Act for them again'
            "
            size="small"
            severity="secondary"
            outlined
            :loading="clientBusy"
            @click="setClientStatus(contact.client.status === 'active' ? 'former' : 'active')"
          />
        </div>
      </div>
    </template>
    <template #content>
      <div v-if="contact.client.id" class="row">
        <strong>{{ contact.client.clientNumber }}</strong>
        <Tag
          :value="contact.client.status"
          :severity="contact.client.status === 'active' ? 'success' : 'secondary'"
        />
      </div>
      <form v-else-if="opening" @submit.prevent="makeClient">
        <label>
          Client number (leave blank to issue the next one)
          <InputText v-model="clientNumber" />
        </label>
        <div class="row">
          <Button type="submit" label="Make client" size="small" :loading="clientBusy" />
          <Button label="Cancel" size="small" text severity="secondary" @click="opening = false" />
        </div>
      </form>
      <span v-else class="hint">Not a client.</span>
    </template>
  </Card>
</template>

<style scoped>
form,
label {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.row {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
</style>
