import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/billing/time',
    name: 'billing-time',
    component: () => import('./views/TimeView.vue'),
    meta: { permission: 'billing.view' },
  },
  {
    path: '/billing/invoices',
    name: 'invoices',
    component: () => import('./views/InvoicesView.vue'),
    meta: { permission: 'billing.view' },
  },
  {
    path: '/billing/invoices/:id(\\d+)',
    name: 'invoice',
    component: () => import('./views/InvoiceView.vue'),
    props: true,
    meta: { permission: 'billing.view' },
  },
  {
    path: '/billing/payments',
    name: 'payments',
    component: () => import('./views/PaymentsView.vue'),
    meta: { permission: 'billing.view' },
  },
  {
    path: '/setup/invoice-details',
    name: 'invoice-details',
    component: () => import('./views/InvoiceSettingsView.vue'),
    meta: { permission: 'billing.view' },
  },
  {
    path: '/setup/billing-rates',
    name: 'billing-rates',
    component: () => import('./views/RatesView.vue'),
    meta: { permission: 'billing.view' },
  },
]

export default routes
