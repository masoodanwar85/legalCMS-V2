import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/contacts',
    name: 'contacts',
    component: () => import('./views/ContactsView.vue'),
    meta: { permission: 'contacts.view' },
  },
  {
    path: '/contacts/new',
    name: 'contact-new',
    component: () => import('./views/ContactView.vue'),
    meta: { permission: 'contacts.manage' },
  },
  {
    path: '/contacts/:id(\\d+)',
    name: 'contact',
    component: () => import('./views/ContactView.vue'),
    props: true,
    meta: { permission: 'contacts.view' },
  },
  {
    path: '/clients',
    name: 'clients',
    component: () => import('./views/ClientsView.vue'),
    meta: { permission: 'clients.view' },
  },
]

export default routes
