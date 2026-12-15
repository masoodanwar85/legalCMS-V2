<script setup lang="ts">
import { computed } from 'vue'
import { useRouter } from 'vue-router'
import Menubar from 'primevue/menubar'
import Button from 'primevue/button'
import { useAuthStore } from '@/stores/auth'

const auth = useAuthStore()
const router = useRouter()

interface NavItem {
  label: string
  icon: string
  route: string
  permission?: string
}

// Feature modules (matters, clients, documents, billing, ...) add their own
// entries here as they are built.
const all: NavItem[] = [
  { label: 'Dashboard', icon: 'pi pi-home', route: '/' },
  { label: 'Enquiries', icon: 'pi pi-inbox', route: '/enquiries', permission: 'intake.view' },
  {
    label: 'Contacts',
    icon: 'pi pi-address-book',
    route: '/contacts',
    permission: 'contacts.view',
  },
  { label: 'Clients', icon: 'pi pi-briefcase', route: '/clients', permission: 'clients.view' },
  { label: 'Users', icon: 'pi pi-users', route: '/admin/users', permission: 'users.view' },
  { label: 'Roles', icon: 'pi pi-shield', route: '/admin/roles', permission: 'roles.view' },
  { label: 'Staff', icon: 'pi pi-id-card', route: '/admin/staff', permission: 'staff.view' },
  {
    label: 'Offices & teams',
    icon: 'pi pi-sitemap',
    route: '/admin/structure',
    permission: 'firm.view',
  },
  {
    label: 'Matter types',
    icon: 'pi pi-tags',
    route: '/setup/matter-types',
    permission: 'setup.view',
  },
  {
    label: 'Numbering',
    icon: 'pi pi-hashtag',
    route: '/setup/numbering',
    permission: 'setup.view',
  },
  { label: 'Firm', icon: 'pi pi-building', route: '/admin/firm', permission: 'firm.view' },
]

// Hiding an entry is a courtesy; the API refuses regardless.
const items = computed(() => all.filter((i) => !i.permission || auth.can(i.permission)))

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
      </template>
      <template #end>
        <span class="who">{{ auth.user?.name }}</span>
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
.who {
  color: var(--p-text-muted-color);
  margin-right: 0.5rem;
}
.content {
  max-width: 1200px;
  margin: 0 auto;
  padding: 1.5rem;
}
</style>
