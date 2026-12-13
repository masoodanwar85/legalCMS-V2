<script setup lang="ts">
import { onMounted, ref } from 'vue'
import Card from 'primevue/card'
import Tag from 'primevue/tag'
import { api, ApiError } from '@/api/client'

interface Health {
  status: string
  name: string
  version: string
}

const health = ref<Health | null>(null)
const failure = ref<string | null>(null)

onMounted(async () => {
  try {
    health.value = (await api.get<Health>('/health')).data
  } catch (e) {
    failure.value = e instanceof ApiError ? e.message : 'The API could not be reached.'
  }
})
</script>

<template>
  <Card>
    <template #title>Welcome to LegalCMS</template>
    <template #content>
      <p>Matters, clients, documents and billing will appear here as each module is built.</p>
      <p>
        API status:
        <Tag
          v-if="health"
          severity="success"
          :value="`${health.name} ${health.version}: ${health.status}`"
        />
        <Tag v-else-if="failure" severity="danger" :value="failure" />
        <Tag v-else severity="secondary" value="checking…" />
      </p>
    </template>
  </Card>
</template>
