import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/admin/import',
    name: 'data-import',
    component: () => import('./views/ImportView.vue'),
    meta: { permission: 'data.import' },
  },
]

export default routes
