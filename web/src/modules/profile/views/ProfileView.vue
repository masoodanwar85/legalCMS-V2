<script setup lang="ts">
import { onMounted, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import Password from 'primevue/password'
import ToggleSwitch from 'primevue/toggleswitch'
import { useToast } from 'primevue/usetoast'
import type { TwoStepSecret } from '@/api/types'
import TwoStepSetup from '@/components/TwoStepSetup.vue'
import RecoveryCodes from '@/components/RecoveryCodes.vue'
import { messageOf } from '@/modules/admin/errors'
import { fieldErrorsOf } from '@/modules/admin/errors'
import {
  beginTwoStep,
  changePassword,
  confirmTwoStep,
  disableTwoStep,
  getProfile,
  setEmailReminders,
  type Profile,
} from '../api'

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

const pw = ref({ current: '', next: '', repeat: '' })
const pwBusy = ref(false)
const pwErrors = ref<Record<string, string>>({})

async function savePassword() {
  pwErrors.value = {}
  if (pw.value.next !== pw.value.repeat) {
    pwErrors.value = { repeat: 'The two new passwords are not the same.' }
    return
  }
  pwBusy.value = true
  try {
    const { message } = await changePassword(pw.value.current, pw.value.next)
    pw.value = { current: '', next: '', repeat: '' }
    toast.add({ severity: 'success', summary: 'Password changed', detail: message, life: 5000 })
  } catch (e) {
    pwErrors.value = fieldErrorsOf(e)
    if (!Object.keys(pwErrors.value).length) pwErrors.value = { form: messageOf(e) }
  } finally {
    pwBusy.value = false
  }
}

const remindersBusy = ref(false)

async function saveEmailReminders(on: boolean) {
  if (!profile.value) return
  remindersBusy.value = true
  failure.value = null
  try {
    profile.value.notifications = await setEmailReminders(on)
    toast.add({
      severity: 'success',
      summary: on ? 'Reminder emails are on' : 'Reminder emails are off',
      life: 3000,
    })
  } catch (e) {
    failure.value = messageOf(e)
    await load()
  } finally {
    remindersBusy.value = false
  }
}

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
        <template #title>Change password</template>
        <template #content>
          <form class="stack" @submit.prevent="savePassword">
            <Message v-if="pwErrors.form" severity="error">{{ pwErrors.form }}</Message>
            <label for="pw-current">Current password</label>
            <Password
              v-model="pw.current"
              input-id="pw-current"
              :feedback="false"
              toggle-mask
              autocomplete="current-password"
              :invalid="!!pwErrors.currentPassword"
              required
            />
            <small v-if="pwErrors.currentPassword" class="field-error">{{
              pwErrors.currentPassword
            }}</small>
            <label for="pw-new">New password (at least 12 characters)</label>
            <Password
              v-model="pw.next"
              input-id="pw-new"
              :feedback="false"
              toggle-mask
              autocomplete="new-password"
              :invalid="!!pwErrors.newPassword"
              required
            />
            <small v-if="pwErrors.newPassword" class="field-error">{{ pwErrors.newPassword }}</small>
            <label for="pw-repeat">The new password again</label>
            <Password
              v-model="pw.repeat"
              input-id="pw-repeat"
              :feedback="false"
              toggle-mask
              autocomplete="new-password"
              :invalid="!!pwErrors.repeat"
              required
            />
            <small v-if="pwErrors.repeat" class="field-error">{{ pwErrors.repeat }}</small>
            <p class="muted">Changing it signs you out everywhere else.</p>
            <Button type="submit" label="Change password" icon="pi pi-key" :loading="pwBusy" />
          </form>
        </template>
      </Card>

      <Card>
        <template #title>Reminder emails</template>
        <template #content>
          <div class="stack">
            <div class="switch-row">
              <ToggleSwitch
                v-model="profile.notifications.emailReminders"
                input-id="p-email-reminders"
                :disabled="remindersBusy"
                data-test="email-reminders"
                @update:model-value="saveEmailReminders"
              />
              <label for="p-email-reminders">Email me my reminders</label>
            </div>
            <p class="muted">
              When a reminder comes due on a task you are assigned, or a deadline you are
              responsible for, you get one email that morning. Each reminder is emailed once. They
              still show in Tasks and Deadlines either way.
            </p>
            <Message v-if="!profile.notifications.emailAvailable" severity="warn">
              This server cannot send email yet, so reminders show on screen only. Ask your
              administrator.
            </Message>
          </div>
        </template>
      </Card>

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
.switch-row {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.field-error {
  color: var(--p-red-500);
}
.muted {
  color: var(--p-text-muted-color);
  margin: 0;
}
</style>
