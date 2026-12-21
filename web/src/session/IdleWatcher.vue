<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import Dialog from 'primevue/dialog'
import Button from 'primevue/button'
import { useAuthStore } from '@/stores/auth'
import { idleStage, lastActivity, recordActivity, shouldPing, SIGNOUT_KEY } from './idle'

const auth = useAuthStore()
const router = useRouter()

const limitMs = computed(() => auth.idleMinutes * 60_000)
const warning = ref(false)
const secondsLeft = ref(60)
let lastPing = Date.now()
let lastWrite = 0
let timer: ReturnType<typeof setInterval> | undefined

/** Throttled: a mouse move fires many times a second. */
function onActivity() {
  const now = Date.now()
  if (now - lastWrite < 10_000) return
  lastWrite = now
  recordActivity(now)
}

async function signOutForIdle(broadcast: boolean) {
  if (timer) clearInterval(timer)
  warning.value = false
  if (broadcast) localStorage.setItem(SIGNOUT_KEY, String(Date.now()))
  await auth.signOut()
  await router.replace({ name: 'login', query: { reason: 'idle' } })
}

async function tick() {
  if (!auth.isSignedIn) return
  const now = Date.now()
  const last = lastActivity()
  const stage = idleStage(now, last, limitMs.value)

  warning.value = stage === 'warn'
  secondsLeft.value = Math.max(0, Math.ceil((last + limitMs.value - now) / 1000))

  if (stage === 'expired') return signOutForIdle(true)

  if (shouldPing(now, last, lastPing, limitMs.value)) {
    lastPing = now
    await auth.load(true)
  }
}

async function stay() {
  recordActivity()
  warning.value = false
  lastPing = Date.now()
  await auth.load(true)
}

function onStorage(event: StorageEvent) {
  if (event.key === SIGNOUT_KEY && event.newValue) void signOutForIdle(false)
}

const EVENTS = ['mousemove', 'keydown', 'click', 'scroll', 'touchstart'] as const

onMounted(() => {
  recordActivity()
  for (const name of EVENTS) window.addEventListener(name, onActivity, { passive: true })
  window.addEventListener('storage', onStorage)
  timer = setInterval(tick, 5_000)
})

onBeforeUnmount(() => {
  for (const name of EVENTS) window.removeEventListener(name, onActivity)
  window.removeEventListener('storage', onStorage)
  if (timer) clearInterval(timer)
})
</script>

<template>
  <Dialog
    :visible="warning"
    modal
    header="Still there?"
    :closable="false"
    :style="{ width: '24rem' }"
    data-test="idle-warning"
  >
    <p>You will be signed out in {{ secondsLeft }} seconds because nothing has happened for a while.</p>
    <template #footer>
      <Button label="Sign out now" severity="secondary" @click="signOutForIdle(true)" />
      <Button label="Stay signed in" icon="pi pi-check" autofocus @click="stay" />
    </template>
  </Dialog>
</template>
