<script setup lang="ts">
import { computed } from 'vue'
import { useRouter } from 'vue-router'
import Menubar from 'primevue/menubar'
import Button from 'primevue/button'
import { useAuthStore } from '@/stores/auth'
import { visibleNavigation } from './navigation'
import IdleWatcher from '@/session/IdleWatcher.vue'

const auth = useAuthStore()
const router = useRouter()

// Categories with submenus; see navigation.ts.
const items = computed(() => visibleNavigation((p) => auth.can(p)))

async function signOut() {
  await auth.signOut()
  await router.replace({ name: 'login' })
}
</script>

<template>
  <div class="layout">
    <Menubar :model="items">
      <template #start>
        <span class="brand"><i class="pi pi-briefcase" /> {{ auth.firm?.name ?? 'LegalCMS' }}</span>
      </template>
      <template #item="{ item, props }">
        <RouterLink v-if="item.route" v-slot="{ href, navigate }" :to="item.route" custom>
          <a :href="href" v-bind="props.action" @click="navigate">
            <span :class="item.icon" />
            <span>{{ item.label }}</span>
          </a>
        </RouterLink>
        <a v-else v-bind="props.action">
          <span :class="item.icon" />
          <span>{{ item.label }}</span>
          <span class="pi pi-angle-down submenu-icon" />
        </a>
      </template>
      <template #end>
        <RouterLink class="who" :to="{ name: 'profile' }" title="Your account">
          <i class="pi pi-user" /> {{ auth.user?.name }}
        </RouterLink>
        <Button
          label="Sign out"
          icon="pi pi-sign-out"
          severity="secondary"
          text
          size="small"
          @click="signOut"
        />
      </template>
    </Menubar>
    <IdleWatcher v-if="auth.isSignedIn" />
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
.submenu-icon {
  font-size: 0.75rem;
}
.who {
  color: var(--p-text-muted-color);
  margin-right: 0.5rem;
  text-decoration: none;
}
.content {
  max-width: 1200px;
  margin: 0 auto;
  padding: 1.5rem;
}
</style>
