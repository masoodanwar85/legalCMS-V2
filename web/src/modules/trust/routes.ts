import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/trust/ledgers',
    name: 'trust-ledgers',
    component: () => import('./views/TrustLedgersView.vue'),
    meta: { permission: 'trust.view' },
  },
  {
    path: '/trust/ledgers/:id(\\d+)',
    name: 'trust-ledger',
    component: () => import('./views/TrustLedgerView.vue'),
    props: true,
    meta: { permission: 'trust.view' },
  },
  {
    path: '/trust/cash-book',
    name: 'trust-cash-book',
    component: () => import('./views/TrustCashBookView.vue'),
    meta: { permission: 'trust.view' },
  },
  {
    path: '/trust/reconciliations',
    name: 'trust-reconciliations',
    component: () => import('./views/TrustReconciliationsView.vue'),
    meta: { permission: 'trust.view' },
  },
  {
    path: '/setup/trust-accounts',
    name: 'trust-accounts',
    component: () => import('./views/TrustAccountsView.vue'),
    meta: { permission: 'trust.view' },
  },
]

export default routes
