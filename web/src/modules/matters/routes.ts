import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/matters',
    name: 'matters',
    component: () => import('./views/MattersView.vue'),
    meta: { permission: 'matters.view' },
  },
  {
    // Opened from an enquiry: /matters/new?enquiryId=12
    path: '/matters/new',
    name: 'matter-new',
    component: () => import('./views/MatterOpenView.vue'),
    meta: { permission: 'matters.manage' },
  },
  {
    path: '/matters/:id(\\d+)',
    name: 'matter',
    component: () => import('./views/MatterView.vue'),
    props: true,
    meta: { permission: 'matters.view' },
  },
  {
    path: '/closed-files',
    name: 'closed-files',
    component: () => import('./views/ClosedFilesView.vue'),
    meta: { permission: 'matters.view' },
  },
  {
    path: '/setup/matter-setup',
    name: 'setup-matter-setup',
    component: () => import('./views/MatterSetupView.vue'),
    meta: { permission: 'setup.view' },
  },
]

export default routes
