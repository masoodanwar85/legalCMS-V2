import { createRouter, createWebHistory } from 'vue-router'
import DashboardView from '@/views/DashboardView.vue'
import LoginView from '@/views/LoginView.vue'
import adminRoutes from '@/modules/admin/routes'
import setupRoutes from '@/modules/setup/routes'
import clientRoutes from '@/modules/clients/routes'
import matterRoutes from '@/modules/matters/routes'
import workflowRoutes from '@/modules/workflow/routes'
import calendarRoutes from '@/modules/calendar/routes'
import documentRoutes from '@/modules/documents/routes'
import billingRoutes from '@/modules/billing/routes'
import trustRoutes from '@/modules/trust/routes'
import estateRoutes from '@/modules/estates/routes'
import profileRoutes from '@/modules/profile/routes'
import aiRoutes from '@/modules/ai/routes'
import importRoutes from '@/modules/imports/routes'
import reportRoutes from '@/modules/reports/routes'
import { useAuthStore } from '@/stores/auth'
import { resolveNavigation } from './guards'

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes: [
    {
      path: '/login',
      name: 'login',
      component: LoginView,
      meta: { public: true, bare: true },
    },
    {
      path: '/',
      name: 'dashboard',
      component: DashboardView,
    },
    {
      path: '/settings',
      name: 'settings',
      component: () => import('@/views/SettingsView.vue'),
    },
    ...adminRoutes,
    ...setupRoutes,
    ...clientRoutes,
    ...matterRoutes,
    ...workflowRoutes,
    ...calendarRoutes,
    ...documentRoutes,
    ...billingRoutes,
    ...trustRoutes,
    ...estateRoutes,
    ...profileRoutes,
    ...aiRoutes,
    ...importRoutes,
    ...reportRoutes,
    { path: '/:pathMatch(.*)*', redirect: { name: 'dashboard' } },
  ],
})

router.beforeEach((to) => resolveNavigation(to, () => useAuthStore()))

export default router
