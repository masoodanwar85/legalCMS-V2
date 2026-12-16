import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/calendar',
    name: 'calendar',
    component: () => import('./views/CalendarView.vue'),
    meta: { permission: 'calendar.view' },
  },
  {
    path: '/deadlines',
    name: 'deadlines',
    component: () => import('./views/DeadlinesView.vue'),
    meta: { permission: 'calendar.view' },
  },
  {
    path: '/deadlines/:id(\\d+)',
    name: 'deadline',
    component: () => import('./views/DeadlineView.vue'),
    props: true,
    meta: { permission: 'calendar.view' },
  },
  {
    path: '/proceedings/:id(\\d+)',
    name: 'proceeding',
    component: () => import('./views/ProceedingView.vue'),
    props: true,
    meta: { permission: 'proceedings.view' },
  },
]

export default routes
