<script setup lang="ts">
import { reactive, ref, watch } from 'vue'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Textarea from 'primevue/textarea'
import { fieldErrorsOf, messageOf } from '@/modules/admin/errors'
import {
  draftInvoiceEmail,
  emailInvoice,
  newIdempotencyKey,
  type InvoiceEmail,
  type InvoiceEmailDraft,
} from '../api'

/** Check, change and send the email that carries an issued invoice's PDF. */
const props = defineProps<{ invoiceId: number }>()
const visible = defineModel<boolean>('visible', { required: true })
const emit = defineEmits<{ sent: [email: InvoiceEmail] }>()

const draft = ref<InvoiceEmailDraft | null>(null)
const form = reactive({ to: '', cc: '', subject: '', body: '' })
const failure = ref<string | null>(null)
const errors = ref<Record<string, string>>({})
const busy = ref(false)

// One key per email the user means to send: trying again after a dropped
// connection sends the same key, so the client is not emailed twice.
let key = ''

async function load() {
  draft.value = null
  failure.value = null
  errors.value = {}
  key = newIdempotencyKey()
  try {
    const found = await draftInvoiceEmail(props.invoiceId)
    draft.value = found
    Object.assign(form, { to: found.to, cc: '', subject: found.subject, body: found.body })
  } catch (e) {
    failure.value = messageOf(e)
  }
}

watch(visible, (shown) => shown && load(), { immediate: true })

async function send() {
  busy.value = true
  failure.value = null
  errors.value = {}
  try {
    const email = await emailInvoice(props.invoiceId, { ...form }, key)
    emit('sent', email)
    if (email.status === 'failed') {
      failure.value =
        'The mail server did not accept the email, so it was not sent. Check the address and try again.'
      key = newIdempotencyKey()
      return
    }
    visible.value = false
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (!Object.keys(errors.value).length) failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <Dialog
    v-model:visible="visible"
    modal
    header="Email invoice"
    class="form-dialog"
    :style="{ width: 'min(36rem, 95vw)' }"
  >
    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <Message v-if="draft && !draft.canSend" severity="warn">
      Email is not set up on this server yet. Download the PDF and send it yourself.
    </Message>

    <form v-if="draft" class="form" @submit.prevent="send">
      <label>
        To
        <InputText v-model="form.to" :invalid="!!errors.to" />
        <small v-if="errors.to" class="error">{{ errors.to }}</small>
        <small v-else-if="!draft.addresses.length" class="hint">
          This client has no email address on their contact page.
        </small>
        <small v-else-if="draft.addresses.length > 1" class="hint">
          On their contact page: {{ draft.addresses.join(', ') }}
        </small>
      </label>
      <label>
        Copy to
        <InputText v-model="form.cc" :invalid="!!errors.cc" />
        <small v-if="errors.cc" class="error">{{ errors.cc }}</small>
      </label>
      <label>
        Subject
        <InputText v-model="form.subject" :invalid="!!errors.subject" />
        <small v-if="errors.subject" class="error">{{ errors.subject }}</small>
      </label>
      <label>
        Message
        <Textarea v-model="form.body" rows="10" auto-resize :invalid="!!errors.body" />
        <small v-if="errors.body" class="error">{{ errors.body }}</small>
      </label>
      <p class="hint small">
        <i class="pi pi-paperclip" aria-hidden="true" /> {{ draft.fileName }}. Replies come to your
        own email address.
      </p>
      <div class="row">
        <Button
          type="submit"
          label="Send"
          icon="pi pi-send"
          :disabled="!draft.canSend"
          :loading="busy"
        />
        <Button label="Cancel" text severity="secondary" @click="visible = false" />
      </div>
    </form>
  </Dialog>
</template>

<style scoped>
.form {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  width: 100%;
}
.form label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.row {
  display: flex;
  gap: 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
  margin: 0;
}
.small {
  font-size: 0.875rem;
}
.error {
  color: var(--p-red-500);
}
</style>
