<script setup lang="ts">
import { ref } from 'vue'
import Button from 'primevue/button'
import Drawer from 'primevue/drawer'
import { useAuthStore } from '@/stores/auth'
import IdleWatcher from '@/session/IdleWatcher.vue'
import SideMenu from './SideMenu.vue'

/** The menu down the left; on a narrow window it opens from a button instead. */
const auth = useAuthStore()
const menuOpen = ref(false)
</script>

<template>
  <div class="layout">
    <header class="bar">
      <Button
        icon="pi pi-bars"
        text
        severity="secondary"
        aria-label="Open the menu"
        @click="menuOpen = true"
      />
      <span class="brand">{{ auth.firm?.name ?? 'LegalCMS' }}</span>
    </header>
    <Drawer v-model:visible="menuOpen" :header="auth.firm?.name ?? 'LegalCMS'">
      <div class="drawer"><SideMenu @navigate="menuOpen = false" /></div>
    </Drawer>

    <aside class="side">
      <span class="brand">{{ auth.firm?.name ?? 'LegalCMS' }}</span>
      <SideMenu />
    </aside>

    <IdleWatcher v-if="auth.isSignedIn" />
    <main class="content">
      <slot />
    </main>
  </div>
</template>

<style scoped>
.layout {
  min-height: 100vh;
  display: grid;
  grid-template-columns: 15rem minmax(0, 1fr);
}
.brand {
  font-weight: 700;
}
.side {
  position: sticky;
  top: 0;
  height: 100vh;
  overflow-y: auto;
  display: flex;
  flex-direction: column;
  gap: 1rem;
  padding: 1.25rem 0.75rem;
  background: var(--p-content-background);
  border-right: 1px solid var(--p-content-border-color);
}
.side .brand {
  padding: 0 0.75rem;
}
.bar {
  display: none;
}
.drawer {
  min-height: 100%;
  display: flex;
}
.content {
  width: 100%;
  max-width: 1200px;
  margin: 0 auto;
  padding: 1.5rem;
}
@media (max-width: 960px) {
  .layout {
    display: block;
  }
  .side {
    display: none;
  }
  .bar {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    padding: 0.5rem 0.75rem;
    background: var(--p-content-background);
    border-bottom: 1px solid var(--p-content-border-color);
  }
  .content {
    padding: 1rem;
  }
}
</style>
