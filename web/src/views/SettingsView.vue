<script setup lang="ts">
import { computed } from 'vue'
import Card from 'primevue/card'
import { useAuthStore } from '@/stores/auth'
import { SETTINGS, isCategory, visibleNavigation } from '@/layouts/navigation'

/** Every page for setting the firm up, in one place and out of the daily menu. */
const auth = useAuthStore()
const groups = computed(() => visibleNavigation((p) => auth.can(p), SETTINGS).filter(isCategory))
</script>

<template>
  <div>
    <h1>Settings</h1>
    <p v-if="!groups.length" class="hint">Your role has no settings to change.</p>
    <div class="groups">
      <Card v-for="group in groups" :key="group.label">
        <template #title>{{ group.label }}</template>
        <template #content>
          <ul>
            <li v-for="page in group.items" :key="page.route">
              <RouterLink :to="page.route">
                <i :class="page.icon" aria-hidden="true" /> {{ page.label }}
              </RouterLink>
            </li>
          </ul>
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
.hint {
  color: var(--p-text-muted-color);
}
.groups {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(18rem, 100%), 1fr));
  gap: 1rem;
  align-items: start;
}
ul {
  list-style: none;
  margin: 0;
  padding: 0;
}
a {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-height: 2.5rem;
  color: inherit;
  text-decoration: none;
}
a:hover {
  color: var(--p-primary-color);
}
i {
  color: var(--p-text-muted-color);
}
</style>
