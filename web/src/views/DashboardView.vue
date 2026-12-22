<script setup lang="ts">
import { computed } from 'vue'
import Message from 'primevue/message'
import DashboardPanel from '@/components/DashboardPanel.vue'
import DashboardList, { type DashboardRow } from '@/components/DashboardList.vue'
import { useAuthStore } from '@/stores/auth'
import {
  addDays,
  deadlineBadge,
  listCalendar,
  listDeadlines,
  whenOf,
  type CalendarFilters,
  type DeadlineFilters,
} from '@/modules/calendar/api'
import { dueBadge, listTasks } from '@/modules/workflow/api'
import { formatMoney, invoiceTotals } from '@/modules/billing/api'
import { listRenewals } from '@/modules/admin/api'
import { isDebit, sydneyToday, trustTotals } from '@/modules/trust/api'

/**
 * What needs this person's attention: their own deadlines, hearings and
 * tasks, anything on their matters that nobody is on, then what clients owe and what is held in trust. Each box appears
 * only with the permission its page needs; the API refuses regardless, and
 * leaves out matters behind an ethical wall.
 */
const auth = useAuthStore()

/** Rows a box shows before "and 3 more". */
const SHOWN = 5

const sees = computed(() => ({
  deadlines: auth.can('calendar.view'),
  hearings: auth.can('calendar.view') && auth.can('proceedings.view'),
  tasks: auth.can('tasks.view'),
  bills: auth.can('billing.view'),
  trust: auth.can('trust.view'),
  renewals: auth.can('staff.view') || auth.can('identity.view'),
}))
const seesNothing = computed(() => !Object.values(sees.value).some(Boolean))

interface List {
  rows: DashboardRow[]
  total: number
}

const present = <T,>(value: T | null | false): value is T => Boolean(value)
const matterOf = (item: { matterNumber?: string; matterTitle?: string }) =>
  [item.matterNumber, item.matterTitle].filter(Boolean).join(' ')

/** Oldest first, so anything overdue leads. */
async function deadlines(whose: DeadlineFilters): Promise<List> {
  const { items, meta } = await listDeadlines(whose, 1, SHOWN)
  return {
    total: meta.total,
    rows: items.map((d) => ({
      key: d.id,
      to: { name: 'deadline', params: { id: d.id } },
      title: d.title,
      detail: `${whenOf(d.dueOn, d.dueTime, d.timezone)} · ${matterOf(d)}`,
      tags: [deadlineBadge(d), !d.verified && { label: 'Not verified', severity: 'warn' }].filter(
        present,
      ),
    })),
  }
}

/** Leaves out listings adjourned or vacated. */
async function hearings(which: CalendarFilters): Promise<DashboardRow[]> {
  const today = sydneyToday()
  return (await listCalendar({ ...which, kinds: 'hearing' }))
    .filter((h) => h.status === 'listed')
    .map((h) => ({
      key: h.id,
      to: { name: 'proceeding', params: { id: h.proceedingId } },
      title: h.title,
      detail: [whenOf(h.date, h.time, h.timezone), h.detail, h.location]
        .filter(Boolean)
        .join(' · '),
      tags: h.date === today ? [{ label: 'Today', severity: 'warn' }] : [],
    }))
}

const myDeadlines = () => deadlines({ mine: true })

/** The next four weeks, the API's default span. */
async function myHearings(): Promise<List> {
  const rows = await hearings({ mine: true })
  return { total: rows.length, rows: rows.slice(0, SHOWN) }
}

/**
 * What nobody is on, on the matters this person is responsible for, and for
 * an owner also on matters with no responsible lawyer. Hearings
 * for the next three months, all of them: no other page lists these.
 */
async function unassigned(): Promise<{ deadlines: List; hearings: DashboardRow[] }> {
  const today = sydneyToday()
  const [due, listed] = await Promise.all([
    deadlines({ unassigned: true }),
    sees.value.hearings
      ? hearings({ unassigned: true, from: today, to: addDays(today, 91) })
      : Promise.resolve([]),
  ])
  return { deadlines: due, hearings: listed }
}

/** By due date; those with none come last. */
async function myTasks(): Promise<List> {
  const { items, meta } = await listTasks({ mine: true }, 1, SHOWN)
  return {
    total: meta.total,
    rows: items.map((t) => ({
      key: t.id,
      to: { name: 'task', params: { id: t.id } },
      title: t.title,
      detail: `${t.dueOn || 'No due date'} · ${matterOf(t)}`,
      tags: [
        dueBadge(t),
        t.status === 'awaiting_approval' && { label: 'Awaiting approval', severity: 'info' },
      ].filter(present),
    })),
  }
}

/** All of them: no other page lists these. */
async function renewals(): Promise<List> {
  const items = await listRenewals()
  return {
    total: items.length,
    rows: items.map((r, index) => ({
      key: index,
      to: r.path,
      title: r.title,
      detail: [r.when, r.context].filter(Boolean).join(' · '),
      tags: r.overdue ? [{ label: 'Overdue', severity: 'danger' }] : [],
    })),
  }
}

const invoices = (n: number) => `${n} ${n === 1 ? 'invoice' : 'invoices'}`
</script>

<template>
  <div class="dashboard">
    <header>
      <h1>Welcome, {{ auth.user?.name }}</h1>
      <p class="hint">{{ auth.firm?.name }}</p>
    </header>

    <Message v-if="seesNothing" severity="info">
      Your role has nothing to show here. Use the menu to open the pages you can see.
    </Message>

    <div class="panels">
      <DashboardPanel
        v-if="sees.deadlines"
        title="My deadlines"
        icon="pi pi-flag"
        :to="{ name: 'deadlines', query: { whose: 'mine' } }"
        link-label="All my deadlines"
        :load="myDeadlines"
      >
        <template #default="{ data }">
          <DashboardList v-bind="data" empty="No open deadlines are assigned to you." />
        </template>
      </DashboardPanel>

      <DashboardPanel
        v-if="sees.hearings"
        title="My hearings, next 4 weeks"
        icon="pi pi-building-columns"
        :to="{ name: 'calendar', query: { whose: 'mine', kinds: 'hearing' } }"
        link-label="My hearings in the calendar"
        :load="myHearings"
      >
        <template #default="{ data }">
          <DashboardList v-bind="data" empty="You are not down to appear at any hearing." />
        </template>
      </DashboardPanel>

      <DashboardPanel
        v-if="sees.tasks"
        title="My tasks"
        icon="pi pi-check-square"
        :to="{ name: 'tasks' }"
        link-label="All my tasks"
        :load="myTasks"
      >
        <template #default="{ data }">
          <DashboardList v-bind="data" empty="No open tasks are assigned to you." />
        </template>
      </DashboardPanel>

      <DashboardPanel
        v-if="sees.deadlines"
        title="Nobody assigned"
        icon="pi pi-user-plus"
        :to="{ name: 'deadlines', query: { whose: 'unassigned' } }"
        link-label="Unassigned deadlines"
        :load="unassigned"
      >
        <template #default="{ data }">
          <p v-if="!data.deadlines.total && !data.hearings.length" class="hint small">
            Nothing is waiting for you to assign someone.
          </p>
          <template v-if="data.deadlines.total">
            <h3>Deadlines with nobody responsible</h3>
            <DashboardList v-bind="data.deadlines" empty="" />
          </template>
          <template v-if="data.hearings.length">
            <h3>Hearings with nobody appearing, next 3 months</h3>
            <DashboardList :rows="data.hearings" :total="data.hearings.length" empty="" />
          </template>
          <p class="hint small note">
            Covers matters you are responsible for. Owners also see matters with no responsible
            lawyer.
          </p>
        </template>
      </DashboardPanel>

      <DashboardPanel
        v-if="sees.renewals"
        title="Renewals and reviews"
        icon="pi pi-refresh"
        :load="renewals"
      >
        <template #default="{ data }">
          <DashboardList
            v-bind="data"
            empty="No practising certificate or identity check needs your attention."
          />
        </template>
      </DashboardPanel>

      <DashboardPanel
        v-if="sees.bills"
        title="Unpaid bills"
        icon="pi pi-wallet"
        :to="{ name: 'invoices' }"
        link-label="Invoices owing"
        :load="invoiceTotals"
      >
        <template #default="{ data }">
          <p class="figure">{{ formatMoney(data.outstanding) }}</p>
          <p class="hint">owing on {{ invoices(data.count) }}</p>
          <p v-if="data.overdueCount" class="alert">
            {{ formatMoney(data.overdue) }} overdue on {{ invoices(data.overdueCount) }}
          </p>
        </template>
      </DashboardPanel>

      <DashboardPanel
        v-if="sees.trust"
        title="Held in trust"
        icon="pi pi-lock"
        :to="{ name: 'trust-ledgers' }"
        link-label="Trust ledgers"
        :load="trustTotals"
      >
        <template #default="{ data }">
          <p class="figure" :class="{ alert: isDebit(data.held) }">{{ formatMoney(data.held) }}</p>
          <p class="hint">on the matters you can see</p>
          <RouterLink
            v-if="data.inDebit"
            class="alert"
            :to="{ name: 'trust-ledgers', query: { inDebit: '1' } }"
          >
            {{ data.inDebit }} {{ data.inDebit === 1 ? 'ledger is' : 'ledgers are' }} in debit
          </RouterLink>
          <dl v-if="data.accounts.length > 1">
            <div v-for="account in data.accounts" :key="account.trustAccountId">
              <dt>{{ account.accountName }}</dt>
              <dd>{{ formatMoney(account.held) }}</dd>
            </div>
          </dl>
        </template>
      </DashboardPanel>
    </div>
  </div>
</template>

<style scoped>
.dashboard {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
p {
  margin: 0;
}
.panels {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 340px), 1fr));
  gap: 1rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.small {
  font-size: 0.875rem;
}
.note {
  margin-top: 0.5rem;
}
h3 {
  margin: 0.5rem 0 0;
  font-size: 0.875rem;
  font-weight: 600;
}
.figure {
  font-size: 1.75rem;
  font-weight: 600;
}
.alert {
  color: var(--p-red-600);
}
dl {
  margin: 0.75rem 0 0;
}
dl div {
  display: flex;
  justify-content: space-between;
  gap: 1rem;
  padding: 0.25rem 0;
  border-top: 1px solid var(--p-content-border-color);
}
dd {
  margin: 0;
  white-space: nowrap;
}
</style>
