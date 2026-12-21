<script setup lang="ts">
import { ref, watch } from 'vue'
import QRCode from 'qrcode'
import InputText from 'primevue/inputtext'
import Button from 'primevue/button'
import Message from 'primevue/message'

/**
 * Scan a QR code (or type the secret), then prove it worked with a code.
 * The QR code is drawn here in the browser: the secret is never sent to an
 * outside service to be turned into a picture.
 */
const props = defineProps<{ secret: string; uri: string; busy?: boolean; failure?: string | null }>()
const emit = defineEmits<{ confirm: [code: string] }>()

const qr = ref<string | null>(null)
const code = ref('')

watch(
  () => props.uri,
  async (uri) => {
    qr.value = uri ? await QRCode.toDataURL(uri, { margin: 1, width: 200 }) : null
  },
  { immediate: true },
)

/** In fours, as most apps show it when typed in by hand. */
const grouped = () => props.secret.replace(/(.{4})/g, '$1 ').trim()
</script>

<template>
  <form class="setup" @submit.prevent="emit('confirm', code)">
    <p>Scan this with an authenticator app (such as Google Authenticator, Microsoft
      Authenticator or 1Password).</p>
    <img v-if="qr" :src="qr" alt="QR code for your authenticator app" width="200" height="200" />
    <p class="muted">Or type this key into the app:</p>
    <code class="secret" data-test="secret">{{ grouped() }}</code>
    <Message v-if="failure" severity="error">{{ failure }}</Message>
    <label for="two-step-code">The 6-digit code the app now shows</label>
    <InputText
      id="two-step-code"
      v-model="code"
      inputmode="numeric"
      autocomplete="one-time-code"
      maxlength="6"
      required
    />
    <Button type="submit" label="Turn on two-step sign-in" icon="pi pi-check" :loading="busy" />
  </form>
</template>

<style scoped>
.setup {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  align-items: flex-start;
}
.secret {
  font-size: 1.05rem;
  letter-spacing: 0.05em;
  word-break: break-all;
}
.muted {
  color: var(--p-text-muted-color);
  margin-bottom: 0;
}
</style>
