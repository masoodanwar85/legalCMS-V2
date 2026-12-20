import type { RouteRecordRaw } from 'vue-router'

const meta = { permission: 'estates.view' }

const routes: RouteRecordRaw[] = [
  { path: '/wills', name: 'wills', component: () => import('./views/WillsView.vue'), meta },
  {
    path: '/wills/:id(\\d+)',
    name: 'will',
    component: () => import('./views/WillView.vue'),
    props: true,
    meta,
  },
  {
    path: '/safe-custody',
    name: 'safe-custody',
    component: () => import('./views/CustodyView.vue'),
    meta,
  },
  { path: '/estates', name: 'estates', component: () => import('./views/EstatesView.vue'), meta },
  {
    path: '/estates/:id(\\d+)',
    name: 'estate',
    component: () => import('./views/EstateView.vue'),
    props: true,
    meta,
  },
]

export default routes
