<script setup lang="ts">
import { ref } from 'vue'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Button from 'primevue/button'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import { requestPasswordReset } from '../api'

const email = ref('')
const busy = ref(false)
const sent = ref<string | null>(null)
const failure = ref<string | null>(null)

async function submit() {
  busy.value = true
  failure.value = null
  try {
    sent.value = (await requestPasswordReset(email.value)).message
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="bare-page">
    <Card class="panel">
      <template #title>Forgot your password?</template>
      <template #content>
        <Message v-if="sent" severity="success" data-test="sent">{{ sent }}</Message>
        <form v-else class="form" @submit.prevent="submit">
          <p class="muted">Enter the email you sign in with. We will send a link to choose a new password.</p>
          <Message v-if="failure" severity="error">{{ failure }}</Message>
          <label for="email">Email</label>
          <InputText id="email" v-model="email" type="email" autocomplete="username" required autofocus />
          <Button type="submit" label="Send the link" icon="pi pi-envelope" :loading="busy" />
        </form>
        <RouterLink :to="{ name: 'login' }" class="back">Back to sign in</RouterLink>
      </template>
    </Card>
  </div>
</template>

<style scoped>
.bare-page {
  min-height: 100vh;
  display: grid;
  place-items: center;
  padding: 1rem;
}
.panel {
  width: 100%;
  max-width: 440px;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.form button {
  margin-top: 1rem;
}
.muted {
  color: var(--p-text-muted-color);
  margin-top: 0;
}
.back {
  display: inline-block;
  margin-top: 1rem;
}
</style>
