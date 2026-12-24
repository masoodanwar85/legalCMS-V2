<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import ClientPanel from '../components/ClientPanel.vue'
import ContactDetails from '../components/ContactDetails.vue'
import ContactForm from '../components/ContactForm.vue'
import IdentityPanel from '../components/IdentityPanel.vue'
import RelationshipsPanel from '../components/RelationshipsPanel.vue'
import { deleteContact, getContact, type Contact } from '../api'

/**
 * One contact, read as plain text; Edit opens the form. Without an id it is the
 * form for a new contact, which then moves to the new contact's page.
 */
const props = defineProps<{ id?: string }>()

const auth = useAuthStore()
const router = useRouter()
const toast = useToast()
const confirm = useConfirm()

const canDelete = computed(() => auth.can('contacts.delete'))
const canMerge = computed(() => auth.can('contacts.merge'))
const canViewClients = computed(() => auth.can('clients.view'))
const canViewIdentity = computed(() => auth.can('identity.view'))

const contact = ref<Contact | null>(null)
const editing = ref(false)
const failure = ref<string | null>(null)

/** Read the contact again, leaving the page and any open form as they are. */
async function load() {
  const id = props.id
  if (!id) return
  failure.value = null
  try {
    const found = await getContact(Number(id))
    if (id === props.id) contact.value = found
  } catch (e) {
    if (id === props.id) failure.value = messageOf(e)
  }
}

watch(
  () => props.id,
  () => {
    contact.value = null
    editing.value = false
    failure.value = null
    load()
  },
  { immediate: true },
)

async function saved(found: Contact) {
  toast.add({
    severity: 'success',
    summary: props.id ? 'Saved' : 'Contact created',
    detail: found.displayName,
    life: 3000,
  })
  if (props.id) {
    contact.value = found
    editing.value = false
  } else {
    await router.replace({ name: 'contact', params: { id: found.id } })
  }
}

async function stale(message: string) {
  toast.add({ severity: 'warn', summary: 'Not saved', detail: message, life: 6000 })
  editing.value = false
  await load()
}

function askDelete() {
  const current = contact.value
  if (!current) return
  confirm.require({
    header: 'Delete contact',
    message: `Delete “${current.displayName}”? Their details and relationships go too.`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: async () => {
      try {
        await deleteContact(current.id)
        toast.add({
          severity: 'success',
          summary: 'Deleted',
          detail: current.displayName,
          life: 3000,
        })
        await router.replace({ name: 'contacts' })
      } catch (e) {
        toast.add({ severity: 'error', summary: 'Not deleted', detail: messageOf(e), life: 6000 })
      }
    },
  })
}
</script>

<template>
  <div class="record-page">
    <header class="page-head">
      <div class="names">
        <RouterLink class="back" :to="{ name: 'contacts' }">
          <i class="pi pi-arrow-left" aria-hidden="true" /> Contacts
        </RouterLink>
        <div class="title">
          <h1>{{ id ? contact?.displayName : 'New contact' }}</h1>
          <Tag v-if="contact?.status === 'archived'" value="Archived" severity="warn" />
        </div>
      </div>
      <div v-if="contact && !editing" class="actions">
        <Button
          v-if="canMerge"
          label="Merge a duplicate"
          severity="secondary"
          text
          @click="router.push({ name: 'contact-merge', query: { keep: contact.id } })"
        />
        <Button v-if="canDelete" label="Delete" severity="danger" text @click="askDelete" />
      </div>
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <ContactForm
      v-if="!id"
      :contact="null"
      @saved="saved"
      @cancel="router.push({ name: 'contacts' })"
    />
    <div v-else-if="contact" :key="contact.id" class="card-columns">
      <ContactForm
        v-if="editing"
        :contact="contact"
        @saved="saved"
        @stale="stale"
        @cancel="editing = false"
      />
      <ContactDetails v-else :contact="contact" @edit="editing = true" />
      <div class="card-stack">
        <ClientPanel v-if="canViewClients" :contact="contact" @changed="load" />
        <RelationshipsPanel :contact="contact" @changed="load" />
        <IdentityPanel v-if="canViewIdentity" :contact-id="contact.id" :kind="contact.kind" />
      </div>
    </div>
  </div>
</template>
