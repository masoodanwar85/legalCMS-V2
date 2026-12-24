<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { NAVIGATION, SETTINGS, isCategory, pageFor, visibleNavigation } from './navigation'

/** The menu: each category opens to show its pages, one at a time. */
const emit = defineEmits<{ navigate: [] }>()

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()

const entries = computed(() => visibleNavigation((p) => auth.can(p)))
const hasSettings = computed(() => visibleNavigation((p) => auth.can(p), SETTINGS).length > 0)

const current = computed(() => pageFor(route.path, NAVIGATION))
const inSettings = computed(
  () => route.path === '/settings' || pageFor(route.path, SETTINGS) !== null,
)

const open = ref('')
watch(
  [current, entries],
  () => {
    const home = entries.value.find(
      (e) => isCategory(e) && e.items.some((page) => page.route === current.value?.route),
    )
    open.value = home?.label ?? ''
  },
  { immediate: true },
)
const toggle = (label: string) => (open.value = open.value === label ? '' : label)

async function signOut() {
  await auth.signOut()
  await router.replace({ name: 'login' })
}
</script>

<template>
  <nav aria-label="Main menu">
    <ul>
      <li v-for="entry in entries" :key="entry.label">
        <template v-if="isCategory(entry)">
          <button
            type="button"
            class="entry"
            :class="{ here: entry.items.some((page) => page.route === current?.route) }"
            :aria-expanded="open === entry.label"
            @click="toggle(entry.label)"
          >
            <i :class="entry.icon" aria-hidden="true" />
            <span class="label">{{ entry.label }}</span>
            <i
              class="chevron"
              :class="open === entry.label ? 'pi pi-angle-up' : 'pi pi-angle-down'"
              aria-hidden="true"
            />
          </button>
          <ul v-if="open === entry.label" class="pages">
            <li v-for="page in entry.items" :key="page.route">
              <RouterLink
                :to="page.route"
                class="entry"
                :class="{ current: page.route === current?.route }"
                :aria-current="page.route === current?.route ? 'page' : undefined"
                @click="emit('navigate')"
              >
                {{ page.label }}
              </RouterLink>
            </li>
          </ul>
        </template>
        <RouterLink
          v-else
          :to="entry.route"
          class="entry"
          :class="{ current: entry.route === current?.route }"
          :aria-current="entry.route === current?.route ? 'page' : undefined"
          @click="emit('navigate')"
        >
          <i :class="entry.icon" aria-hidden="true" />
          <span class="label">{{ entry.label }}</span>
        </RouterLink>
      </li>
    </ul>

    <ul class="foot">
      <li v-if="hasSettings">
        <RouterLink
          to="/settings"
          class="entry"
          :class="{ current: inSettings }"
          :aria-current="inSettings ? 'page' : undefined"
          @click="emit('navigate')"
        >
          <i class="pi pi-cog" aria-hidden="true" />
          <span class="label">Settings</span>
        </RouterLink>
      </li>
      <li>
        <RouterLink
          :to="{ name: 'profile' }"
          class="entry"
          :class="{ current: route.name === 'profile' }"
          title="Your account"
          @click="emit('navigate')"
        >
          <i class="pi pi-user" aria-hidden="true" />
          <span class="label">{{ auth.user?.name }}</span>
        </RouterLink>
      </li>
      <li>
        <button type="button" class="entry" @click="signOut">
          <i class="pi pi-sign-out" aria-hidden="true" />
          <span class="label">Sign out</span>
        </button>
      </li>
    </ul>
  </nav>
</template>

<style scoped>
nav {
  flex: 1;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 1.5rem;
}
ul {
  list-style: none;
  margin: 0;
  padding: 0;
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
}
.entry {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  min-height: 2.5rem;
  padding: 0.25rem 0.75rem;
  border: 0;
  border-radius: var(--p-content-border-radius);
  background: transparent;
  color: var(--p-text-color);
  font: inherit;
  text-align: left;
  text-decoration: none;
  cursor: pointer;
}
.entry:hover {
  background: var(--p-content-hover-background);
}
.entry:focus-visible {
  outline: 2px solid var(--p-primary-color);
  outline-offset: -2px;
}
.entry .label {
  flex: 1;
  min-width: 0;
  overflow-wrap: anywhere;
}
.here {
  font-weight: 600;
}
.chevron {
  color: var(--p-text-muted-color);
  font-size: 0.75rem;
}
.current,
.current:hover {
  background: var(--p-highlight-background);
  color: var(--p-highlight-color);
  font-weight: 600;
}
.pages {
  margin-bottom: 0.25rem;
}
.pages .entry {
  min-height: 2.25rem;
  padding-left: 2.5rem;
  font-size: 0.9375rem;
}
</style>
