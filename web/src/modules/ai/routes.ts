import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/setup/ai-providers',
    name: 'ai-providers',
    component: () => import('./views/AiProvidersView.vue'),
    meta: { permission: 'ai.providers.manage' },
  },
]

export default routes
