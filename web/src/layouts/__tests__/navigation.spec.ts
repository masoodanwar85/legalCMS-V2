import { describe, expect, it } from 'vitest'
import { NAVIGATION, visibleNavigation, type NavCategory } from '../navigation'

const labels = (entries: ReturnType<typeof visibleNavigation>) => entries.map((e) => e.label)

describe('navigation', () => {
  it('shows everything to someone with every permission', () => {
    expect(labels(visibleNavigation(() => true))).toEqual(labels(NAVIGATION))
  })

  it('drops pages without permission, and empty categories', () => {
    const can = (p: string) => p === 'contacts.view'
    const visible = visibleNavigation(can)
    expect(labels(visible)).toEqual(['Dashboard', 'Clients'])
    expect((visible[1] as NavCategory).items.map((i) => i.label)).toEqual(['Contacts'])
  })

  it('does not change the shared menu', () => {
    visibleNavigation(() => false)
    expect((NAVIGATION[1] as NavCategory).items.length).toBe(3)
  })

  it('lists every page once', () => {
    const routes = NAVIGATION.flatMap((e) =>
      'items' in e ? e.items.map((i) => i.route) : [e.route],
    )
    expect(new Set(routes).size).toBe(routes.length)
  })
})
