import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/admin/users',
    name: 'admin-users',
    component: () => import('./views/UsersView.vue'),
    meta: { permission: 'users.view' },
  },
  {
    path: '/admin/roles',
    name: 'admin-roles',
    component: () => import('./views/RolesView.vue'),
    meta: { permission: 'roles.view' },
  },
  {
    path: '/admin/firm',
    name: 'admin-firm',
    component: () => import('./views/FirmView.vue'),
    meta: { permission: 'firm.view' },
  },
]

export default routes
