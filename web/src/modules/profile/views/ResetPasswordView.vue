<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRoute } from 'vue-router'
import Card from 'primevue/card'
import Password from 'primevue/password'
import Button from 'primevue/button'
import Message from 'primevue/message'
import { messageOf } from '@/modules/admin/errors'
import { resetPassword } from '../api'

const route = useRoute()
const token = computed(() => (typeof route.query.token === 'string' ? route.query.token : ''))

const password = ref('')
const repeat = ref('')
const busy = ref(false)
const done = ref<string | null>(null)
const failure = ref<string | null>(null)

async function submit() {
  failure.value = null
  if (password.value !== repeat.value) {
    failure.value = 'The two passwords are not the same.'
    return
  }
  busy.value = true
  try {
    done.value = (await resetPassword(token.value, password.value)).message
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
      <template #title>Choose a new password</template>
      <template #content>
        <Message v-if="done" severity="success" data-test="done">{{ done }}</Message>
        <Message v-else-if="!token" severity="error">
          This link is not complete. Open it again from the email, or ask for a new one.
        </Message>
        <form v-else class="form" @submit.prevent="submit">
          <Message v-if="failure" severity="error" data-test="failure">{{ failure }}</Message>
          <label for="new-password">New password (at least 12 characters)</label>
          <Password
            v-model="password"
            input-id="new-password"
            :feedback="false"
            toggle-mask
            autocomplete="new-password"
            required
            fluid
          />
          <label for="repeat-password">The same again</label>
          <Password
            v-model="repeat"
            input-id="repeat-password"
            :feedback="false"
            toggle-mask
            autocomplete="new-password"
            required
            fluid
          />
          <Button type="submit" label="Set password" icon="pi pi-check" :loading="busy" />
        </form>
        <RouterLink :to="{ name: 'login' }" class="back">Sign in</RouterLink>
        <RouterLink v-if="!done" :to="{ name: 'forgot-password' }" class="back">Ask for a new link</RouterLink>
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
.back {
  display: inline-block;
  margin: 1rem 1rem 0 0;
}
</style>
