import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/tasks',
    name: 'tasks',
    component: () => import('./views/MyTasksView.vue'),
    meta: { permission: 'tasks.view' },
  },
  {
    path: '/tasks/:id(\\d+)',
    name: 'task',
    component: () => import('./views/TaskView.vue'),
    props: true,
    meta: { permission: 'tasks.view' },
  },
  {
    path: '/setup/workflows',
    name: 'setup-workflows',
    component: () => import('./views/WorkflowTemplatesView.vue'),
    meta: { permission: 'tasks.view' },
  },
  {
    path: '/setup/workflows/:id(\\d+)',
    name: 'setup-workflow',
    component: () => import('./views/WorkflowTemplateView.vue'),
    props: true,
    meta: { permission: 'tasks.view' },
  },
]

export default routes
