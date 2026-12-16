import type { RouteRecordRaw } from 'vue-router'

const routes: RouteRecordRaw[] = [
  {
    path: '/documents/:id(\\d+)',
    name: 'document',
    component: () => import('./views/DocumentView.vue'),
    props: true,
    meta: { permission: 'documents.view' },
  },
  {
    path: '/setup/templates',
    name: 'document-templates',
    component: () => import('./views/TemplatesView.vue'),
    meta: { permission: 'documents.view' },
  },
  {
    path: '/setup/templates/:id(\\d+)',
    name: 'document-template',
    component: () => import('./views/TextEditorView.vue'),
    props: (route) => ({ id: route.params.id, kind: 'template' }),
    meta: { permission: 'documents.view' },
  },
  {
    path: '/setup/clauses/:id(\\d+)',
    name: 'clause',
    component: () => import('./views/TextEditorView.vue'),
    props: (route) => ({ id: route.params.id, kind: 'clause' }),
    meta: { permission: 'documents.view' },
  },
]

export default routes
