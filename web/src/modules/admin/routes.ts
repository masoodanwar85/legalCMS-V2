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
    path: '/admin/staff',
    name: 'admin-staff',
    component: () => import('./views/StaffView.vue'),
    meta: { permission: 'staff.view' },
  },
  {
    path: '/admin/structure',
    name: 'admin-structure',
    component: () => import('./views/StructureView.vue'),
    meta: { permission: 'firm.view' },
  },
  {
    path: '/admin/firm',
    name: 'admin-firm',
    component: () => import('./views/FirmView.vue'),
    meta: { permission: 'firm.view' },
  },
  {
    path: '/admin/change-log',
    name: 'admin-change-log',
    component: () => import('./views/ChangeLogView.vue'),
    meta: { permission: 'audit.view' },
  },
]

export default routes
