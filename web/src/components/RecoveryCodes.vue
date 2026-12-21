<script setup lang="ts">
import Button from 'primevue/button'
import Message from 'primevue/message'

/** Shown once, straight after two-step is turned on. */
const props = defineProps<{ codes: string[] }>()
const emit = defineEmits<{ done: [] }>()

function copy() {
  void navigator.clipboard?.writeText(props.codes.join('\n'))
}
</script>

<template>
  <div class="codes">
    <Message severity="warn">
      Keep these recovery codes somewhere safe. Each one signs you in once if you lose your phone.
      They will not be shown again.
    </Message>
    <ol data-test="recovery-codes">
      <li v-for="c in codes" :key="c"><code>{{ c }}</code></li>
    </ol>
    <div class="actions">
      <Button label="Copy" icon="pi pi-copy" severity="secondary" @click="copy" />
      <Button label="I have saved them" icon="pi pi-check" @click="emit('done')" />
    </div>
  </div>
</template>

<style scoped>
.codes ol {
  columns: 2;
  padding-left: 1.5rem;
}
.actions {
  display: flex;
  gap: 0.5rem;
}
</style>
