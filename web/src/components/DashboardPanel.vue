<script setup lang="ts" generic="T">
import { onMounted, ref, shallowRef } from 'vue'
import type { RouteLocationRaw } from 'vue-router'
import Card from 'primevue/card'
import Message from 'primevue/message'
import Skeleton from 'primevue/skeleton'
import Button from 'primevue/button'
import { messageOf } from '@/modules/admin/errors'

/**
 * One box on the dashboard. It loads its own data, so a slow or failed one
 * leaves the others alone, and a failure is shown as a failure: "nothing due"
 * must only ever mean nothing is due.
 */
const props = defineProps<{
  title: string
  icon: string
  /** The full list this box is a summary of. None: the box is the whole list. */
  to?: RouteLocationRaw
  linkLabel?: string
  load: () => Promise<T>
}>()

const data = shallowRef<T | null>(null)
const failure = ref<string | null>(null)

async function refresh() {
  failure.value = null
  try {
    data.value = await props.load()
  } catch (e) {
    failure.value = messageOf(e)
  }
}

onMounted(refresh)
</script>

<template>
  <Card class="panel">
    <template #title>
      <h2><i :class="icon" aria-hidden="true" /> {{ title }}</h2>
    </template>
    <template #content>
      <Message v-if="failure" severity="error">
        {{ failure }}
        <Button label="Try again" text size="small" @click="refresh" />
      </Message>
      <slot v-else-if="data !== null" :data="data" />
      <Skeleton v-else height="4rem" />
    </template>
    <template v-if="to" #footer>
      <RouterLink :to="to">{{ linkLabel }}</RouterLink>
    </template>
  </Card>
</template>

<style scoped>
h2 {
  margin: 0;
  font-size: 1.1rem;
}
h2 i {
  color: var(--p-primary-color);
  margin-right: 0.25rem;
}
.panel :deep(.p-card-body) {
  height: 100%;
}
.panel :deep(.p-card-content) {
  flex: 1;
}
a {
  color: var(--p-primary-color);
}
</style>
