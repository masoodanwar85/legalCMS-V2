<script setup lang="ts">
import { computed } from 'vue'
import DashboardPanel from '@/components/DashboardPanel.vue'
import DashboardList, { type DashboardRow } from '@/components/DashboardList.vue'
import { useAuthStore } from '@/stores/auth'
import {
  deadlineBadge,
  labelOf as calendarLabel,
  listDeadlines,
  listProceedings,
  whenOf,
  type Hearing,
} from '@/modules/calendar/api'
import { assigneeNames, dueBadge, listTasks } from '@/modules/workflow/api'
import { headingOf, listCommunications } from '@/modules/communications/api'
import { formatMoney, matterBilling } from '@/modules/billing/api'
import { matterTrust } from '@/modules/trust/api'
import { labelOf, soonestFirst, type Matter } from '../api'

/**
 * The matter at a glance: what is due next, what was last said, where the
 * money stands and who is on it. Each box appears only with the permission its
 * tab needs, and is read afresh each time the overview is opened.
 */
const props = defineProps<{ matter: Matter }>()
const auth = useAuthStore()

const SHOWN = 5
const sees = computed(() => ({
  tasks: auth.can('tasks.view'),
  deadlines: auth.can('calendar.view'),
  court: auth.can('proceedings.view'),
  messages: auth.can('communications.view'),
  billing: auth.can('billing.view'),
  trust: auth.can('trust.view'),
}))
const seesDates = computed(() => sees.value.tasks || sees.value.deadlines || sees.value.court)
const tab = (name: string) => ({ query: { tab: name } })

type DatedRow = DashboardRow & { due: string }
const present = <T,>(value: T | null | false): value is T => Boolean(value)

/** Open tasks and deadlines and each case's next listing, soonest first. */
async function comingUp(): Promise<{ rows: DashboardRow[]; total: number }> {
  const matterId = props.matter.id
  const [tasks, deadlines, proceedings] = await Promise.all([
    // A matter's tasks come in workflow order, not by date: read them all to find the soonest.
    sees.value.tasks ? listTasks({ matterId }, 1, 100) : null,
    sees.value.deadlines ? listDeadlines({ matterId }, 1, SHOWN) : null,
    sees.value.court ? listProceedings(matterId) : [],
  ])
  const dated: DatedRow[] = [
    ...(tasks?.items ?? []).map((t) => ({
      key: t.id,
      due: t.dueOn,
      to: { name: 'task', params: { id: t.id } },
      title: t.title,
      detail: ['Task', t.dueOn || 'no due date', assigneeNames(t)].filter(Boolean).join(' · '),
      tags: [dueBadge(t)].filter(present),
    })),
    ...(deadlines?.items ?? []).map((d) => ({
      key: d.id,
      due: `${d.dueOn} ${d.dueTime}`.trim(),
      to: { name: 'deadline', params: { id: d.id } },
      title: d.title,
      detail: `Deadline · ${whenOf(d.dueOn, d.dueTime, d.timezone)}`,
      tags: [deadlineBadge(d), !d.verified && { label: 'Not verified', severity: 'warn' }].filter(
        present,
      ),
    })),
    ...proceedings.flatMap((p) => {
      if (!p.nextHearing || !('id' in p.nextHearing)) return []
      const next = p.nextHearing as Hearing
      return [
        {
          key: next.id,
          due: `${next.listedOn} ${next.listedTime}`.trim(),
          to: { name: 'proceeding', params: { id: p.id } },
          title: `${calendarLabel(next.kind)}: ${p.title}`,
          detail: ['Court', whenOf(next.listedOn, next.listedTime, next.timezone), next.location]
            .filter(Boolean)
            .join(' · '),
          tags: [],
        },
      ]
    }),
  ]
  const hearings = dated.length - (tasks?.items.length ?? 0) - (deadlines?.items.length ?? 0)
  return {
    // Keys only have to be unique here, and a task and a deadline can share an id.
    rows: soonestFirst(dated)
      .slice(0, SHOWN)
      .map((row, index) => ({ ...row, key: index })),
    total: (tasks?.meta.total ?? 0) + (deadlines?.meta.total ?? 0) + hearings,
  }
}

async function lastSaid() {
  const { items } = await listCommunications(props.matter.id)
  return items
    .filter((c) => !c.withdrawnAt)
    .slice(0, 3)
    .map((c) => ({
      key: c.id,
      to: tab('emails'),
      title: c.subject,
      detail: `${headingOf(c)} · ${c.occurredLocal}`,
      tags: [],
    }))
}

async function money() {
  const [bills, trust] = await Promise.all([
    sees.value.billing ? matterBilling(props.matter.id) : null,
    sees.value.trust ? matterTrust(props.matter.id) : null,
  ])
  const figures: { label: string; value: string; warn?: string }[] = []
  if (bills) {
    figures.push(
      { label: 'Unbilled time', value: formatMoney(bills.unbilledTime) },
      { label: 'Owing', value: formatMoney(bills.outstanding) },
    )
    if ('amountExGst' in bills.estimate)
      figures.push({
        label: 'Estimate used',
        value: `${bills.estimateUsedPercent}% of ${formatMoney(bills.estimate.amountExGst)}`,
        warn: bills.overEstimate ? 'Over estimate' : undefined,
      })
  }
  if (trust) figures.push({ label: 'Held in trust', value: formatMoney(trust.held) })
  return figures
}

/** The clients, who is responsible, and the other side. */
const people = computed(() => [
  ...props.matter.clients.map((c) => ({ key: `c${c.id}`, name: c.name, role: 'Client' })),
  ...props.matter.team
    .filter((t) => t.role === 'responsible')
    .map((t) => ({ key: `t${t.id}`, name: t.name, role: labelOf(t.role) })),
  ...props.matter.participants
    .filter((p) => p.role === 'other_party')
    .map((p) => ({ key: `p${p.id}`, name: p.name, role: labelOf(p.role) })),
])
const everyone = computed(
  () => props.matter.clients.length + props.matter.team.length + props.matter.participants.length,
)
</script>

<template>
  <div class="columns">
    <div class="column">
      <DashboardPanel
        v-if="seesDates"
        v-slot="{ data }"
        title="Coming up"
        icon="pi pi-calendar"
        :to="sees.tasks || sees.deadlines ? tab('tasks') : tab('court')"
        :link-label="sees.tasks || sees.deadlines ? 'Tasks and dates' : 'Court'"
        :load="comingUp"
      >
        <DashboardList
          :rows="data.rows"
          :total="data.total"
          empty="No open tasks, deadlines or listings that you can see."
        />
      </DashboardPanel>
      <DashboardPanel
        v-if="sees.messages"
        v-slot="{ data }"
        title="Latest"
        icon="pi pi-comments"
        :to="tab('emails')"
        link-label="Emails and notes"
        :load="lastSaid"
      >
        <DashboardList :rows="data" :total="data.length" empty="Nothing recorded yet." />
      </DashboardPanel>
    </div>
    <div class="column">
      <DashboardPanel
        v-if="sees.billing || sees.trust"
        v-slot="{ data }"
        title="Money"
        icon="pi pi-wallet"
        :to="tab('money')"
        link-label="Time, bills and trust"
        :load="money"
      >
        <dl>
          <div v-for="figure in data" :key="figure.label">
            <dt>{{ figure.label }}</dt>
            <dd>{{ figure.value }}</dd>
            <dd v-if="figure.warn" class="warn">{{ figure.warn }}</dd>
          </div>
        </dl>
      </DashboardPanel>
      <DashboardPanel
        title="People"
        icon="pi pi-users"
        :to="tab('file')"
        :link-label="`Everyone on the matter (${everyone})`"
        :load="async () => true"
      >
        <ul>
          <li v-for="person in people" :key="person.key">
            <span class="name">{{ person.name }}</span>
            <span class="hint">{{ person.role }}</span>
          </li>
        </ul>
      </DashboardPanel>
    </div>
  </div>
</template>

<style scoped>
.columns {
  display: grid;
  grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
  gap: 1rem;
  align-items: start;
}
.column {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
@media (max-width: 760px) {
  .columns {
    grid-template-columns: minmax(0, 1fr);
  }
}
dl {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(8rem, 1fr));
  gap: 1rem;
  margin: 0.5rem 0 0;
}
dt,
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
dd {
  margin: 0;
  font-weight: 600;
}
.warn {
  color: var(--p-red-600);
  font-weight: 500;
}
ul {
  list-style: none;
  margin: 0;
  padding: 0;
}
li {
  display: flex;
  flex-direction: column;
  padding: 0.5rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.name {
  font-weight: 500;
}
</style>
