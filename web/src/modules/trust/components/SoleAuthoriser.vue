<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import Card from 'primevue/card'
import Message from 'primevue/message'
import ToggleSwitch from 'primevue/toggleswitch'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { saveTrustSettings, trustSettings } from '../api'

/** Whether one person may both prepare and authorise a payment out of trust. */
const auth = useAuthStore()
const canManage = computed(() => auth.can('trust.manage'))

const on = ref(false)
const busy = ref(true)
const failure = ref<string | null>(null)

async function attempt(work: () => ReturnType<typeof trustSettings>) {
  busy.value = true
  failure.value = null
  try {
    on.value = (await work()).soleAuthoriser
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

onMounted(() => attempt(trustSettings))
</script>

<template>
  <Card class="block">
    <template #title>Authorising payments</template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
      <label class="row">
        <ToggleSwitch
          :model-value="on"
          :disabled="busy || !canManage"
          @update:model-value="(value: boolean) => attempt(() => saveTrustSettings(value))"
        />
        One person may prepare and authorise the same payment
      </label>
      <p class="hint">
        For a sole practitioner. Leave it off if two people can withdraw trust money: a second
        person then has to check every payment.
      </p>
    </template>
  </Card>
</template>

<style scoped>
.block {
  margin-top: 1rem;
}
.row {
  display: flex;
  gap: 0.75rem;
  align-items: center;
}
.hint {
  margin-bottom: 0;
  color: var(--p-text-muted-color);
}
</style>
