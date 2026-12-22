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
    path: '/contacts/duplicates',
    name: 'contact-duplicates',
    component: () => import('./views/DuplicatesView.vue'),
    meta: { permission: 'contacts.merge' },
  },
  {
    path: '/contacts/merge',
    name: 'contact-merge',
    component: () => import('./views/MergeView.vue'),
    props: (route) => ({
      keep: Number(route.query.keep) || 0,
      gone: Number(route.query.gone) || 0,
    }),
    meta: { permission: 'contacts.merge' },
  },
  {
    path: '/contacts/:id(\\d+)',
    name: 'contact',
    component: () => import('./views/ContactView.vue'),
    props: true,
    meta: { permission: 'contacts.view' },
  },
  {
    path: '/enquiries',
    name: 'enquiries',
    component: () => import('./views/EnquiriesView.vue'),
    meta: { permission: 'intake.view' },
  },
  {
    path: '/enquiries/new',
    name: 'enquiry-new',
    component: () => import('./views/EnquiryView.vue'),
    meta: { permission: 'intake.manage' },
  },
  {
    path: '/enquiries/:id(\\d+)',
    name: 'enquiry',
    component: () => import('./views/EnquiryView.vue'),
    props: true,
    meta: { permission: 'intake.view' },
  },
  {
    path: '/clients',
    name: 'clients',
    component: () => import('./views/ClientsView.vue'),
    meta: { permission: 'clients.view' },
  },
]

export default routes
