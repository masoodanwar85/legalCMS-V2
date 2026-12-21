<script setup lang="ts">
import { ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Card from 'primevue/card'
import InputText from 'primevue/inputtext'
import Password from 'primevue/password'
import Button from 'primevue/button'
import Message from 'primevue/message'
import { ApiError } from '@/api/client'
import type { TwoStepSecret } from '@/api/types'
import { useAuthStore } from '@/stores/auth'
import TwoStepSetup from '@/components/TwoStepSetup.vue'
import RecoveryCodes from '@/components/RecoveryCodes.vue'

const auth = useAuthStore()
const router = useRouter()
const route = useRoute()

/**
 * password -> code (two-step is on) -> signed in
 * password -> setup (the firm requires two-step) -> codes -> signed in
 */
const step = ref<'password' | 'code' | 'setup' | 'codes'>('password')
const email = ref('')
const password = ref('')
const code = ref('')
const useRecovery = ref(false)
const challenge = ref('')
const secret = ref<TwoStepSecret | null>(null)
const recoveryCodes = ref<string[]>([])
const busy = ref(false)
const failure = ref<string | null>(null)
const notice = ref(
  route.query.reason === 'idle' ? 'You were signed out because nothing happened for a while.' : null,
)

async function run(action: () => Promise<void>) {
  failure.value = null
  busy.value = true
  try {
    await action()
  } catch (e) {
    if (e instanceof ApiError && e.code === 'unknown_firm') {
      failure.value = 'This address does not belong to a firm. Open your firm’s own address.'
    } else if (e instanceof ApiError && e.code === 'challenge_expired') {
      restart(e.message)
    } else if (e instanceof ApiError) {
      failure.value = e.message
    } else {
      failure.value = 'The server could not be reached.'
    }
  } finally {
    busy.value = false
  }
}

function restart(message: string) {
  step.value = 'password'
  password.value = ''
  code.value = ''
  failure.value = message
}

async function finish() {
  const redirect = typeof route.query.redirect === 'string' ? route.query.redirect : '/'
  await router.replace(redirect)
}

const submitPassword = () =>
  run(async () => {
    const next = await auth.signIn(email.value, password.value)
    if (!next) return finish()
    challenge.value = next.challenge
    if (next.twoStep === 'two_step') {
      step.value = 'code'
      return
    }
    secret.value = await auth.beginRequiredSetup(next.challenge)
    step.value = 'setup'
  })

const submitCode = () =>
  run(async () => {
    await auth.completeTwoStep(
      challenge.value,
      useRecovery.value ? { recoveryCode: code.value } : { code: code.value },
    )
    await finish()
  })

const confirmSetup = (value: string) =>
  run(async () => {
    recoveryCodes.value = await auth.confirmRequiredSetup(challenge.value, value)
    step.value = 'codes'
  })
</script>

<template>
  <div class="login">
    <Card class="panel">
      <template #title>
        <span class="brand"><i class="pi pi-briefcase" /> LegalCMS</span>
      </template>
      <template #subtitle>Sign in to your firm</template>
      <template #content>
        <form v-if="step === 'password'" class="form" @submit.prevent="submitPassword">
          <Message v-if="notice && !failure" severity="info" data-test="notice">{{ notice }}</Message>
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
          <RouterLink :to="{ name: 'forgot-password' }" class="forgot">Forgot password?</RouterLink>
        </form>

        <form v-else-if="step === 'code'" class="form" @submit.prevent="submitCode">
          <Message v-if="failure" severity="error" data-test="failure">{{ failure }}</Message>
          <label for="code">{{
            useRecovery ? 'A recovery code' : 'The 6-digit code from your authenticator app'
          }}</label>
          <InputText
            id="code"
            v-model="code"
            :inputmode="useRecovery ? 'text' : 'numeric'"
            autocomplete="one-time-code"
            required
            autofocus
          />
          <Button type="submit" label="Continue" icon="pi pi-sign-in" :loading="busy" />
          <Button
            type="button"
            :label="useRecovery ? 'Use a code from the app' : 'Lost your phone? Use a recovery code'"
            link
            @click="((useRecovery = !useRecovery), (code = ''))"
          />
        </form>

        <div v-else-if="step === 'setup' && secret">
          <Message severity="info">Your firm requires two-step sign-in. Set it up to continue.</Message>
          <TwoStepSetup
            :secret="secret.secret"
            :uri="secret.uri"
            :busy="busy"
            :failure="failure"
            @confirm="confirmSetup"
          />
        </div>

        <RecoveryCodes v-else-if="step === 'codes'" :codes="recoveryCodes" @done="finish" />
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
  max-width: 440px;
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
.forgot {
  align-self: center;
  margin-top: 0.5rem;
}
</style>
