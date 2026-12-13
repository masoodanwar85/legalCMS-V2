import { createRouter, createWebHistory } from 'vue-router'
import DashboardView from '@/views/DashboardView.vue'
import LoginView from '@/views/LoginView.vue'
import adminRoutes from '@/modules/admin/routes'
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
    ...adminRoutes,
    { path: '/:pathMatch(.*)*', redirect: { name: 'dashboard' } },
  ],
})

router.beforeEach((to) => resolveNavigation(to, () => useAuthStore()))

export default router
