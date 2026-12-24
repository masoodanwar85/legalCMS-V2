<script setup lang="ts">
import { computed, nextTick, ref, useTemplateRef, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import Button from 'primevue/button'
import Menu from 'primevue/menu'
import Message from 'primevue/message'
import Tab from 'primevue/tab'
import TabList from 'primevue/tablist'
import TabPanel from 'primevue/tabpanel'
import TabPanels from 'primevue/tabpanels'
import Tabs from 'primevue/tabs'
import Tag from 'primevue/tag'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import OverviewPanel from '../components/OverviewPanel.vue'
import DetailsPanel from '../components/DetailsPanel.vue'
import PeoplePanel from '../components/PeoplePanel.vue'
import LinkedMattersPanel from '../components/LinkedMattersPanel.vue'
import TimelinePanel from '../components/TimelinePanel.vue'
import WallsPanel from '../components/WallsPanel.vue'
import EngagementPanel from '../components/EngagementPanel.vue'
import InstructionsPanel from '../components/InstructionsPanel.vue'
import ClosurePanel from '../components/ClosurePanel.vue'
import RecordsPanel from '../components/RecordsPanel.vue'
import MatterTasksPanel from '@/modules/workflow/components/MatterTasksPanel.vue'
import MatterDeadlinesPanel from '@/modules/calendar/components/MatterDeadlinesPanel.vue'
import MatterProceedingsPanel from '@/modules/calendar/components/MatterProceedingsPanel.vue'
import MatterCommunicationsPanel from '@/modules/communications/components/MatterCommunicationsPanel.vue'
import MatterDocumentsPanel from '@/modules/documents/components/MatterDocumentsPanel.vue'
import MatterBillingPanel from '@/modules/billing/components/MatterBillingPanel.vue'
import MatterCostsPanel from '@/modules/billing/components/MatterCostsPanel.vue'
import MatterTrustPanel from '@/modules/trust/components/MatterTrustPanel.vue'
import MatterEstatePanel from '@/modules/estates/components/MatterEstatePanel.vue'
import { getMatter, headlineOf, labelOf, severityOfStatus, type Matter } from '../api'
import { matterTabs, type MatterTab } from '../tabs'

/**
 * The matter workspace: a short overview, and a tab for each kind of work.
 * The tab is in the address (`?tab=money`), so Back and a shared link return
 * to it. A tab's cards load when it is first opened and then stay, so a
 * half-written form survives a look at another tab.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()

const matter = ref<Matter | null>(null)
const loading = ref(false)
const failure = ref<string | null>(null)

async function load() {
  const id = props.id
  loading.value = true
  failure.value = null
  try {
    const found = await getMatter(Number(id))
    if (id === props.id) matter.value = found
  } catch (e) {
    if (id !== props.id) return
    failure.value = messageOf(e)
    matter.value = null
  } finally {
    if (id === props.id) loading.value = false
  }
}

async function reload() {
  const id = props.id
  try {
    const found = await getMatter(Number(id))
    if (id === props.id) matter.value = found
  } catch (e) {
    if (id === props.id) failure.value = messageOf(e)
  }
}

// ---- tabs ------------------------------------------------------------------------------

const tabs = computed(() => matterTabs((p) => auth.can(p)))
const tab = computed<MatterTab>(
  () => tabs.value.find((t) => t.value === route.query.tab)?.value ?? 'overview',
)
const opened = ref(new Set<MatterTab>())
watch(() => props.id, load, { immediate: true })
watch(
  [() => props.id, tab],
  ([id], [oldId]) => {
    if (id !== oldId) opened.value = new Set()
    opened.value.add(tab.value)
  },
  { immediate: true },
)

// Money and dates changed on other tabs add entries here without reading the matter again.
watch(tab, (now) => {
  if (now === 'history' && matter.value) reload()
})

const show = (value: string | number) =>
  router.push({ query: value === 'overview' ? {} : { tab: String(value) } })

// ---- add -------------------------------------------------------------------------------

const tasksPanel = useTemplateRef('tasksPanel')
const deadlinesPanel = useTemplateRef('deadlinesPanel')
const messagesPanel = useTemplateRef('messagesPanel')
const documentsPanel = useTemplateRef('documentsPanel')
const billingPanel = useTemplateRef('billingPanel')
const timelinePanel = useTemplateRef('timelinePanel')

/** Open a tab, then one of its forms. */
async function startOn(where: MatterTab, start: () => void) {
  if (tab.value !== where) await show(where)
  await nextTick()
  start()
}

const isClosed = computed(() => matter.value?.status === 'closed')
const canRecordTime = computed(
  () => auth.can('billing.view') && auth.can('billing.manage') && !isClosed.value,
)
const recordTime = () => startOn('money', () => billingPanel.value?.start('time'))

const addItems = computed(() =>
  [
    {
      label: 'Task',
      icon: 'pi pi-check-square',
      shown: auth.can('tasks.view') && auth.can('tasks.manage') && !isClosed.value,
      command: () => startOn('tasks', () => tasksPanel.value?.start('task')),
    },
    {
      label: 'Deadline',
      icon: 'pi pi-flag',
      shown: auth.can('calendar.view') && auth.can('calendar.manage') && !isClosed.value,
      command: () => startOn('tasks', () => deadlinesPanel.value?.start()),
    },
    {
      label: 'Phone call',
      icon: 'pi pi-phone',
      shown: auth.can('communications.view') && auth.can('communications.manage'),
      command: () => startOn('emails', () => messagesPanel.value?.start('call')),
    },
    {
      label: 'File note',
      icon: 'pi pi-pencil',
      shown: auth.can('communications.view') && auth.can('communications.manage'),
      command: () => startOn('emails', () => messagesPanel.value?.start('file_note')),
    },
    {
      label: 'Document',
      icon: 'pi pi-upload',
      shown: auth.can('documents.view') && auth.can('documents.manage'),
      command: () => startOn('documents', () => documentsPanel.value?.start('upload')),
    },
    {
      label: 'Timeline note',
      icon: 'pi pi-history',
      shown: auth.can('matters.manage'),
      command: () => startOn('history', () => timelinePanel.value?.start()),
    },
  ].filter((item) => item.shown),
)
const addMenu = useTemplateRef('addMenu')
</script>

<template>
  <div class="page">
    <header class="head">
      <div class="names">
        <RouterLink class="back" :to="{ name: 'matters' }">
          <i class="pi pi-arrow-left" aria-hidden="true" /> Matters
        </RouterLink>
        <div v-if="matter" class="title">
          <h1>{{ headlineOf(matter) }}</h1>
          <Tag :value="labelOf(matter.status)" :severity="severityOfStatus[matter.status]" />
          <Tag v-if="matter.restricted" value="Restricted" icon="pi pi-lock" severity="danger" />
          <Tag
            v-if="matter.origin === 'import'"
            value="Imported, no conflict check recorded here"
            severity="warn"
          />
        </div>
        <div v-if="matter" class="hint">
          {{ [matter.areaName, matter.typeName, matter.stageName].filter(Boolean).join(' · ') }}
        </div>
      </div>
      <div v-if="matter" class="actions">
        <Button
          v-if="canRecordTime"
          label="Record time"
          severity="secondary"
          outlined
          @click="recordTime"
        />
        <template v-if="addItems.length">
          <Button
            label="Add"
            icon="pi pi-plus"
            aria-haspopup="true"
            aria-controls="matter-add"
            @click="(event) => addMenu?.toggle(event)"
          />
          <Menu id="matter-add" ref="addMenu" :model="addItems" popup />
        </template>
      </div>
    </header>

    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <Tabs v-if="matter && !loading" :key="matter.id" :value="tab" scrollable @update:value="show">
      <TabList>
        <Tab v-for="t in tabs" :key="t.value" :value="t.value">{{ t.label }}</Tab>
      </TabList>
      <TabPanels>
        <TabPanel value="overview">
          <OverviewPanel v-if="tab === 'overview'" :matter="matter" />
        </TabPanel>

        <TabPanel value="tasks">
          <div v-if="opened.has('tasks')" class="cards">
            <MatterTasksPanel
              v-if="auth.can('tasks.view')"
              ref="tasksPanel"
              :matter="matter"
              @changed="reload"
            />
            <MatterDeadlinesPanel
              v-if="auth.can('calendar.view')"
              ref="deadlinesPanel"
              :matter="matter"
            />
          </div>
        </TabPanel>

        <TabPanel value="court">
          <MatterProceedingsPanel v-if="opened.has('court')" :matter="matter" />
        </TabPanel>

        <TabPanel value="emails">
          <div v-if="opened.has('emails')" class="cards">
            <MatterCommunicationsPanel
              v-if="auth.can('communications.view')"
              ref="messagesPanel"
              :matter="matter"
              @changed="reload"
            />
            <InstructionsPanel :matter="matter" @changed="reload" />
          </div>
        </TabPanel>

        <TabPanel value="documents">
          <MatterDocumentsPanel
            v-if="opened.has('documents')"
            ref="documentsPanel"
            :matter="matter"
          />
        </TabPanel>

        <TabPanel value="money">
          <div v-if="opened.has('money')" class="cards">
            <template v-if="auth.can('billing.view')">
              <MatterBillingPanel ref="billingPanel" :matter="matter" />
              <MatterCostsPanel :matter="matter" />
            </template>
            <MatterTrustPanel v-if="auth.can('trust.view')" :matter="matter" />
          </div>
        </TabPanel>

        <TabPanel value="file">
          <div v-if="opened.has('file')" class="columns">
            <div class="cards">
              <DetailsPanel :matter="matter" @changed="reload" />
              <EngagementPanel :matter="matter" @changed="reload" />
              <MatterEstatePanel
                v-if="auth.can('estates.view')"
                :matter="matter"
                @changed="reload"
              />
              <ClosurePanel :matter="matter" @changed="reload" />
              <RecordsPanel :matter="matter" @changed="reload" />
            </div>
            <div class="cards">
              <PeoplePanel :matter="matter" @changed="reload" />
              <LinkedMattersPanel :matter="matter" @changed="reload" />
              <WallsPanel v-if="auth.can('matters.walls')" :matter="matter" @changed="reload" />
            </div>
          </div>
        </TabPanel>

        <TabPanel value="history">
          <TimelinePanel
            v-if="opened.has('history')"
            ref="timelinePanel"
            :matter="matter"
            @changed="reload"
          />
        </TabPanel>
      </TabPanels>
    </Tabs>
  </div>
</template>

<style scoped>
.page {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
.head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 0.75rem 1rem;
}
.names {
  flex: 1 1 24rem;
  min-width: 0;
}
.back {
  display: inline-flex;
  align-items: center;
  gap: 0.35rem;
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
  text-decoration: none;
}
.back:hover {
  color: var(--p-primary-color);
}
.title {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.25rem 0.75rem;
  margin: 0.25rem 0;
}
h1 {
  margin: 0;
  font-size: 1.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.actions {
  display: flex;
  gap: 0.5rem;
}
.cards {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  min-width: 0;
}
.columns {
  display: grid;
  grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
  gap: 1rem;
  align-items: start;
}
@media (max-width: 760px) {
  .columns {
    grid-template-columns: minmax(0, 1fr);
  }
}
.page :deep(.p-tab) {
  font-family: inherit;
}
/* The tabs sit on the page itself; the cards under them carry the white. */
.page :deep(.p-tablist),
.page :deep(.p-tablist-content),
.page :deep(.p-tablist-tab-list),
.page :deep(.p-tabpanels) {
  background: transparent;
}
.page :deep(.p-tabpanels) {
  padding: 1rem 0 0;
}
</style>
