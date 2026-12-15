import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/setup/matter-types',
    name: 'setup-matter-types',
    component: () => import('./views/MatterTypesView.vue'),
    meta: { permission: 'setup.view' },
  },
  {
    path: '/setup/numbering',
    name: 'setup-numbering',
    component: () => import('./views/NumberingView.vue'),
    meta: { permission: 'setup.view' },
  },
]

export default routes
