<script setup lang="ts">
import { onMounted, ref } from 'vue'
import Card from 'primevue/card'
import Tag from 'primevue/tag'
import { api, ApiError } from '@/api/client'
import { useAuthStore } from '@/stores/auth'
import { listRoles, listUsers } from '@/modules/admin/api'

interface Health {
  status: string
  name: string
  version: string
}

const auth = useAuthStore()
const health = ref<Health | null>(null)
const failure = ref<string | null>(null)
const userCount = ref<number | null>(null)
const roleCount = ref<number | null>(null)

onMounted(async () => {
  try {
    health.value = (await api.get<Health>('/health')).data
  } catch (e) {
    failure.value = e instanceof ApiError ? e.message : 'The API could not be reached.'
  }
  // Each tile only for what the user may see; a refusal just leaves it out.
  if (auth.can('users.view')) {
    listUsers(1, 1)
      .then((r) => (userCount.value = r.meta.total))
      .catch(() => {})
  }
  if (auth.can('roles.view')) {
    listRoles()
      .then((r) => (roleCount.value = r.length))
      .catch(() => {})
  }
})
</script>

<template>
  <div class="dashboard">
    <Card>
      <template #title>Welcome, {{ auth.user?.name }}</template>
      <template #subtitle>{{ auth.firm?.name }}</template>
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

    <div class="tiles">
      <RouterLink v-if="userCount !== null" to="/admin/users" class="tile">
        <Card>
          <template #content>
            <i class="pi pi-users" />
            <strong>{{ userCount }}</strong>
            <span>Users</span>
          </template>
        </Card>
      </RouterLink>
      <RouterLink v-if="roleCount !== null" to="/admin/roles" class="tile">
        <Card>
          <template #content>
            <i class="pi pi-shield" />
            <strong>{{ roleCount }}</strong>
            <span>Roles</span>
          </template>
        </Card>
      </RouterLink>
    </div>
  </div>
</template>

<style scoped>
.dashboard {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.tiles {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
  gap: 1rem;
}
.tile {
  text-decoration: none;
  color: inherit;
}
.tile :deep(.p-card-content) {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}
.tile i {
  font-size: 1.5rem;
  color: var(--p-primary-color);
}
.tile strong {
  font-size: 1.5rem;
}
</style>
