<script setup lang="ts">
import Menubar from 'primevue/menubar'

// Feature modules (matters, clients, documents, billing, ...) add their own
// entries here as they are built.
const items = [{ label: 'Dashboard', icon: 'pi pi-home', route: '/' }]
</script>

<template>
  <div class="layout">
    <Menubar :model="items">
      <template #start>
        <span class="brand"><i class="pi pi-briefcase" /> LegalCMS</span>
      </template>
      <template #item="{ item, props }">
        <RouterLink v-if="item.route" v-slot="{ href, navigate }" :to="item.route" custom>
          <a :href="href" v-bind="props.action" @click="navigate">
            <span :class="item.icon" />
            <span>{{ item.label }}</span>
          </a>
        </RouterLink>
      </template>
    </Menubar>
    <main class="content">
      <slot />
    </main>
  </div>
</template>

<style scoped>
.layout {
  min-height: 100vh;
}
.brand {
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  font-weight: 600;
  margin-right: 1.5rem;
}
.content {
  max-width: 1200px;
  margin: 0 auto;
  padding: 1.5rem;
}
</style>
