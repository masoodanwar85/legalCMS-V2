/**
 * The side menu: categories, each with its pages. Feature modules (matters,
 * documents, billing, ...) add a category or a page here as they are built.
 * Pages for setting the firm up go in SETTINGS instead: they are listed on the
 * Settings page, so the menu itself stays short.
 *
 * Hiding an entry is a courtesy; the API refuses regardless.
 */

export interface NavPage {
  label: string
  icon: string
  route: string
  /** Shown only to users with this permission. None: everyone signed in. */
  permission?: string
  /** Paths of pages opened from this one that do not start with its route. */
  also?: string[]
}

export interface NavCategory {
  label: string
  icon: string
  items: NavPage[]
}

/** A page on its own (the dashboard) or a category with a submenu. */
export type NavEntry = NavPage | NavCategory

export const NAVIGATION: NavEntry[] = [
  { label: 'Dashboard', icon: 'pi pi-home', route: '/' },
  {
    label: 'Clients',
    icon: 'pi pi-briefcase',
    items: [
      { label: 'Enquiries', icon: 'pi pi-inbox', route: '/enquiries', permission: 'intake.view' },
      {
        label: 'Contacts',
        icon: 'pi pi-address-book',
        route: '/contacts',
        permission: 'contacts.view',
      },
      { label: 'Clients', icon: 'pi pi-briefcase', route: '/clients', permission: 'clients.view' },
    ],
  },
  {
    label: 'Matters',
    icon: 'pi pi-folder',
    items: [
      {
        label: 'Matters',
        icon: 'pi pi-folder-open',
        route: '/matters',
        permission: 'matters.view',
        also: ['/proceedings', '/documents'],
      },
      { label: 'Tasks', icon: 'pi pi-check-square', route: '/tasks', permission: 'tasks.view' },
      {
        label: 'Closed files',
        icon: 'pi pi-box',
        route: '/closed-files',
        permission: 'matters.view',
      },
    ],
  },
  {
    label: 'Wills & estates',
    icon: 'pi pi-bookmark',
    items: [
      { label: 'Wills', icon: 'pi pi-file', route: '/wills', permission: 'estates.view' },
      {
        label: 'Safe custody',
        icon: 'pi pi-lock',
        route: '/safe-custody',
        permission: 'estates.view',
      },
      { label: 'Estates', icon: 'pi pi-folder', route: '/estates', permission: 'estates.view' },
    ],
  },
  {
    label: 'Calendar',
    icon: 'pi pi-calendar',
    items: [
      {
        label: 'Calendar',
        icon: 'pi pi-calendar',
        route: '/calendar',
        permission: 'calendar.view',
      },
      { label: 'Deadlines', icon: 'pi pi-flag', route: '/deadlines', permission: 'calendar.view' },
    ],
  },
  {
    label: 'Billing',
    icon: 'pi pi-wallet',
    items: [
      { label: 'My time', icon: 'pi pi-clock', route: '/billing/time', permission: 'billing.view' },
      {
        label: 'Invoices',
        icon: 'pi pi-file',
        route: '/billing/invoices',
        permission: 'billing.view',
      },
      {
        label: 'Payments',
        icon: 'pi pi-money-bill',
        route: '/billing/payments',
        permission: 'billing.view',
      },
    ],
  },
  {
    label: 'Trust',
    icon: 'pi pi-lock',
    items: [
      { label: 'Ledgers', icon: 'pi pi-book', route: '/trust/ledgers', permission: 'trust.view' },
      {
        label: 'Cash book',
        icon: 'pi pi-list',
        route: '/trust/cash-book',
        permission: 'trust.view',
      },
      {
        label: 'Reconciliations',
        icon: 'pi pi-check-square',
        route: '/trust/reconciliations',
        permission: 'trust.view',
      },
    ],
  },
  {
    label: 'Reports',
    icon: 'pi pi-chart-bar',
    items: [
      {
        label: 'Unpaid bills',
        icon: 'pi pi-hourglass',
        route: '/reports/unpaid-bills',
        permission: 'reports.money',
      },
      {
        label: 'Time per person',
        icon: 'pi pi-stopwatch',
        route: '/reports/time',
        permission: 'reports.money',
      },
      {
        label: 'Matters by status',
        icon: 'pi pi-chart-pie',
        route: '/reports/matters',
        permission: 'matters.view',
      },
    ],
  },
]

/** The Settings page: how the firm is set up, seldom needed day to day. */
export const SETTINGS: NavCategory[] = [
  {
    label: 'Firm',
    icon: 'pi pi-building',
    items: [
      {
        label: 'Firm details',
        icon: 'pi pi-building',
        route: '/admin/firm',
        permission: 'firm.view',
      },
      {
        label: 'Offices & teams',
        icon: 'pi pi-sitemap',
        route: '/admin/structure',
        permission: 'firm.view',
      },
      { label: 'Staff', icon: 'pi pi-id-card', route: '/admin/staff', permission: 'staff.view' },
      {
        label: 'Import data',
        icon: 'pi pi-upload',
        route: '/admin/import',
        permission: 'data.import',
      },
    ],
  },
  {
    label: 'Access',
    icon: 'pi pi-shield',
    items: [
      { label: 'Users', icon: 'pi pi-users', route: '/admin/users', permission: 'users.view' },
      { label: 'Roles', icon: 'pi pi-shield', route: '/admin/roles', permission: 'roles.view' },
      {
        label: 'Change log',
        icon: 'pi pi-history',
        route: '/admin/change-log',
        permission: 'audit.view',
      },
    ],
  },
  {
    label: 'Setup',
    icon: 'pi pi-cog',
    items: [
      {
        label: 'Matter types',
        icon: 'pi pi-tags',
        route: '/setup/matter-types',
        permission: 'setup.view',
      },
      {
        label: 'Stages & fields',
        icon: 'pi pi-list-check',
        route: '/setup/matter-setup',
        permission: 'setup.view',
      },
      {
        label: 'Numbering',
        icon: 'pi pi-hashtag',
        route: '/setup/numbering',
        permission: 'setup.view',
      },
      {
        label: 'Document templates',
        icon: 'pi pi-file-edit',
        route: '/setup/templates',
        permission: 'documents.view',
        also: ['/setup/clauses'],
      },
      {
        label: 'Billing rates',
        icon: 'pi pi-percentage',
        route: '/setup/billing-rates',
        permission: 'billing.view',
      },
      {
        label: 'Invoice details',
        icon: 'pi pi-receipt',
        route: '/setup/invoice-details',
        permission: 'billing.view',
      },
      {
        label: 'Trust accounts',
        icon: 'pi pi-building-columns',
        route: '/setup/trust-accounts',
        permission: 'trust.view',
      },
      {
        label: 'Workflows',
        icon: 'pi pi-sitemap',
        route: '/setup/workflows',
        permission: 'tasks.view',
      },
      {
        label: 'AI providers',
        icon: 'pi pi-sparkles',
        route: '/setup/ai-providers',
        permission: 'ai.providers.manage',
      },
    ],
  },
]

export const isCategory = (entry: NavEntry): entry is NavCategory => 'items' in entry

/**
 * The menu this user may see: pages they lack the permission for are left
 * out, and so is a category left with no pages.
 */
export function visibleNavigation(
  can: (permission: string) => boolean,
  entries = NAVIGATION,
): NavEntry[] {
  const allowed = (page: NavPage) => !page.permission || can(page.permission)
  const visible: NavEntry[] = []
  for (const entry of entries) {
    if (!isCategory(entry)) {
      if (allowed(entry)) visible.push(entry)
      continue
    }
    const items = entry.items.filter(allowed)
    if (items.length) visible.push({ ...entry, items })
  }
  return visible
}

const within = (path: string, base: string) =>
  path === base || (base !== '/' && path.startsWith(`${base}/`))

/** The menu page a path belongs to: `/matters/4` belongs to Matters. */
export function pageFor(path: string, entries: NavEntry[]): NavPage | null {
  const pages = entries.flatMap((entry) => (isCategory(entry) ? entry.items : [entry]))
  return (
    pages.find((page) => [page.route, ...(page.also ?? [])].some((base) => within(path, base))) ??
    null
  )
}
