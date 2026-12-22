<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Message from 'primevue/message'
import Textarea from 'primevue/textarea'
import { useAuthStore } from '@/stores/auth'
import { fieldErrorsOf, isStale, messageOf } from '@/modules/admin/errors'
import { getInvoiceSettings, saveInvoiceSettings, type InvoiceSettings } from '../api'

/** What the firm prints on every invoice. The address comes from its first office. */
const auth = useAuthStore()
const canChange = computed(() => auth.can('firm.settings.manage'))

const form = ref<InvoiceSettings | null>(null)
const failure = ref<string | null>(null)
const notice = ref<string | null>(null)
const errors = ref<Record<string, string>>({})
const busy = ref(false)

async function load() {
  try {
    form.value = await getInvoiceSettings()
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function save() {
  if (!form.value) return
  busy.value = true
  failure.value = null
  notice.value = null
  errors.value = {}
  try {
    form.value = await saveInvoiceSettings(form.value)
    notice.value = 'Saved. Invoices made from now on show these details.'
  } catch (e) {
    errors.value = fieldErrorsOf(e)
    if (isStale(e)) {
      failure.value =
        'Someone changed these details since you opened them. They have been reloaded.'
      await load()
    } else if (!Object.keys(errors.value).length) {
      failure.value = messageOf(e)
    }
  } finally {
    busy.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="page">
    <h1>Invoice details</h1>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
    <Message v-if="notice" severity="success" @close="notice = null">{{ notice }}</Message>

    <Card v-if="form">
      <template #content>
        <p class="hint">
          Printed on every invoice, with the address of your first office. The software does not
          check that your invoices meet the Legal Profession Uniform Law or tax invoice rules. Have
          a lawyer check the wording.
        </p>
        <form class="form" @submit.prevent="save">
          <label>
            Firm name on invoices
            <InputText
              v-model="form.legalName"
              :disabled="!canChange"
              :invalid="!!errors.legalName"
            />
            <small v-if="errors.legalName" class="error">{{ errors.legalName }}</small>
            <small v-else class="hint">Empty: the name on Firm details.</small>
          </label>
          <label>
            ABN
            <InputText v-model="form.abn" :disabled="!canChange" :invalid="!!errors.abn" />
            <small v-if="errors.abn" class="error">{{ errors.abn }}</small>
          </label>
          <label>
            Heading
            <InputText
              v-model="form.heading"
              placeholder="Invoice"
              :disabled="!canChange"
              :invalid="!!errors.heading"
            />
            <small v-if="errors.heading" class="error">{{ errors.heading }}</small>
          </label>
          <label>
            How to pay
            <Textarea
              v-model="form.paymentDetails"
              rows="4"
              auto-resize
              placeholder="Account name, BSB, account number and what to quote"
              :disabled="!canChange"
              :invalid="!!errors.paymentDetails"
            />
            <small v-if="errors.paymentDetails" class="error">{{ errors.paymentDetails }}</small>
          </label>
          <label>
            Text at the end
            <Textarea
              v-model="form.closingText"
              rows="6"
              auto-resize
              :disabled="!canChange"
              :invalid="!!errors.closingText"
            />
            <small v-if="errors.closingText" class="error">{{ errors.closingText }}</small>
            <small v-else class="hint">For example, any notice your bills must carry.</small>
          </label>
          <div v-if="canChange">
            <Button type="submit" label="Save" :loading="busy" />
          </div>
        </form>
      </template>
    </Card>
  </div>
</template>

<style scoped>
h1 {
  margin: 0 0 1rem;
  font-size: 1.5rem;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  max-width: 40rem;
}
.form label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.error {
  color: var(--p-red-500);
}
</style>
