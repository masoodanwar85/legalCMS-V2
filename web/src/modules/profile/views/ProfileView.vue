<script setup lang="ts">
import { onMounted, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import Password from 'primevue/password'
import { useToast } from 'primevue/usetoast'
import type { TwoStepSecret } from '@/api/types'
import TwoStepSetup from '@/components/TwoStepSetup.vue'
import RecoveryCodes from '@/components/RecoveryCodes.vue'
import { messageOf } from '@/modules/admin/errors'
import { beginTwoStep, confirmTwoStep, disableTwoStep, getProfile, type Profile } from '../api'

const toast = useToast()

const profile = ref<Profile | null>(null)
const failure = ref<string | null>(null)
const busy = ref(false)
const pending = ref<TwoStepSecret | null>(null)
const codes = ref<string[]>([])
const turningOff = ref(false)
const offPassword = ref('')

async function load() {
  try {
    profile.value = await getProfile()
  } catch (e) {
    failure.value = messageOf(e)
  }
}

onMounted(load)

async function act(action: () => Promise<void>) {
  failure.value = null
  busy.value = true
  try {
    await action()
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    busy.value = false
  }
}

const start = () =>
  act(async () => {
    pending.value = await beginTwoStep()
  })

const confirm = (code: string) =>
  act(async () => {
    codes.value = await confirmTwoStep(code)
    pending.value = null
    await load()
  })

const turnOff = () =>
  act(async () => {
    await disableTwoStep(offPassword.value)
    turningOff.value = false
    offPassword.value = ''
    toast.add({ severity: 'success', summary: 'Two-step sign-in is off', life: 3000 })
    await load()
  })
</script>

<template>
  <div class="page">
    <h1>Your account</h1>
    <Message v-if="failure && !pending" severity="error">{{ failure }}</Message>

    <div v-if="profile" class="grid">
      <Card>
        <template #title>Two-step sign-in</template>
        <template #content>
          <RecoveryCodes v-if="codes.length" :codes="codes" @done="codes = []" />

          <TwoStepSetup
            v-else-if="pending"
            :secret="pending.secret"
            :uri="pending.uri"
            :busy="busy"
            :failure="failure"
            @confirm="confirm"
          />

          <div v-else class="stack">
            <p>
              <Tag
                :value="profile.twoStep.enabled ? 'On' : 'Off'"
                :severity="profile.twoStep.enabled ? 'success' : 'secondary'"
                data-test="two-step-state"
              />
              <span v-if="profile.twoStep.required"> Your firm requires it.</span>
            </p>
            <p class="muted">
              After your password, you also type a code from an app on your phone. Someone who
              learns your password still cannot sign in.
            </p>
            <p v-if="profile.twoStep.enabled" class="muted">
              Recovery codes left: {{ profile.twoStep.recoveryCodesLeft }}
            </p>
            <Message v-if="!profile.twoStep.enabled && !profile.twoStep.available" severity="warn">
              Two-step sign-in has not been set up on this server yet. Ask your administrator.
            </Message>
            <Button
              v-if="!profile.twoStep.enabled"
              label="Set up two-step sign-in"
              icon="pi pi-shield"
              :disabled="!profile.twoStep.available"
              :loading="busy"
              @click="start"
            />
            <template v-else-if="!profile.twoStep.required">
              <Button
                v-if="!turningOff"
                label="Turn off"
                severity="secondary"
                @click="turningOff = true"
              />
              <form v-else class="stack" @submit.prevent="turnOff">
                <label for="off-password">Your password, to turn it off</label>
                <Password
                  v-model="offPassword"
                  input-id="off-password"
                  :feedback="false"
                  toggle-mask
                  autocomplete="current-password"
                  required
                />
                <Button type="submit" label="Turn off two-step sign-in" severity="danger" :loading="busy" />
              </form>
            </template>
          </div>
        </template>
      </Card>
    </div>
  </div>
</template>

<style scoped>
h1 {
  margin: 0 0 1rem;
  font-size: 1.5rem;
}
.grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 1rem;
}
.stack {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  align-items: flex-start;
}
.muted {
  color: var(--p-text-muted-color);
  margin: 0;
}
</style>
