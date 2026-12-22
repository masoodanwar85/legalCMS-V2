import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/reports/unpaid-bills',
    name: 'report-unpaid-bills',
    component: () => import('./views/UnpaidBillsView.vue'),
    meta: { permission: 'billing.view' },
  },
  {
    path: '/reports/time',
    name: 'report-time',
    component: () => import('./views/TimeReportView.vue'),
    meta: { permission: 'billing.view' },
  },
  {
    path: '/reports/matters',
    name: 'report-matters',
    component: () => import('./views/MattersReportView.vue'),
    meta: { permission: 'matters.view' },
  },
]

export default routes
