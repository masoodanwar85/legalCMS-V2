<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Password from 'primevue/password'
import Button from 'primevue/button'
import Message from 'primevue/message'
import { ApiError } from '@/api/client'
import { useAuthStore } from '@/stores/auth'

const auth = useAuthStore()
const router = useRouter()
const route = useRoute()

const email = ref('')
const password = ref('')
const busy = ref(false)
const failure = ref<string | null>(null)

async function submit() {
  failure.value = null
  busy.value = true
  try {
    await auth.signIn(email.value, password.value)
    const redirect = typeof route.query.redirect === 'string' ? route.query.redirect : '/'
    await router.replace(redirect)
  } catch (e) {
    if (e instanceof ApiError && e.code === 'unknown_firm') {
      failure.value = 'This address does not belong to a firm. Open your firm’s own address.'
    } else if (e instanceof ApiError) {
      failure.value = e.message
    } else {
      failure.value = 'The server could not be reached.'
    }
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="login">
    <Card class="panel">
      <template #title>
        <span class="brand"><i class="pi pi-briefcase" /> LegalCMS</span>
      </template>
      <template #subtitle>Sign in to your firm</template>
      <template #content>
        <form class="form" @submit.prevent="submit">
          <Message v-if="failure" severity="error" data-test="failure">{{ failure }}</Message>
          <label for="email">Email</label>
          <InputText
            id="email"
            v-model="email"
            type="email"
            autocomplete="username"
            required
            autofocus
          />
          <label for="password">Password</label>
          <Password
            v-model="password"
            input-id="password"
            :feedback="false"
            toggle-mask
            autocomplete="current-password"
            required
            fluid
          />
          <Button type="submit" label="Sign in" icon="pi pi-sign-in" :loading="busy" />
        </form>
      </template>
    </Card>
  </div>
</template>

<style scoped>
.login {
  min-height: 100vh;
  display: grid;
  place-items: center;
  padding: 1rem;
}
.panel {
  width: 100%;
  max-width: 400px;
}
.brand {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.form label {
  font-weight: 500;
  margin-top: 0.5rem;
}
.form button {
  margin-top: 1rem;
}
</style>
