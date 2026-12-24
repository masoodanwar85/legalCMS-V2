<script setup lang="ts">
import { computed, ref, useTemplateRef, watch } from 'vue'
import { useRouter } from 'vue-router'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Menu from 'primevue/menu'
import Message from 'primevue/message'
import Tab from 'primevue/tab'
import TabList from 'primevue/tablist'
import TabPanel from 'primevue/tabpanel'
import TabPanels from 'primevue/tabpanels'
import Tabs from 'primevue/tabs'
import Tag from 'primevue/tag'
import { usePageTabs } from '@/layouts/usePageTabs'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import ListingsPanel from '../components/ListingsPanel.vue'
import OrdersPanel from '../components/OrdersPanel.vue'
import FilingsPanel from '../components/FilingsPanel.vue'
import ServicePanel from '../components/ServicePanel.vue'
import PartiesPanel from '../components/PartiesPanel.vue'
import ProceedingDetails from '../components/ProceedingDetails.vue'
import { useChanges } from '../useChanges'
import {
  deadlineBadge,
  getProceeding,
  labelOf,
  unlinkMatter,
  whenOf,
  type Proceeding,
} from '../api'

/**
 * One court proceeding, a tab for each kind of record: when it is listed and
 * what is due, the orders, what was filed and served, and who it is between.
 */
const props = defineProps<{ id: string }>()

const auth = useAuthStore()
const router = useRouter()
const canManage = computed(() => auth.can('proceedings.manage'))

const proceeding = ref<Proceeding | null>(null)
const loadError = ref<string | null>(null)

async function read(id: string) {
  const found = await getProceeding(Number(id))
  if (id === props.id) proceeding.value = found
}
async function load() {
  const id = props.id
  proceeding.value = null
  loadError.value = null
  try {
    await read(id)
  } catch (e) {
    if (id === props.id) loadError.value = messageOf(e)
  }
}
watch(() => props.id, load, { immediate: true })
const reload = () => read(props.id)

const { failure, confirmRemove } = useChanges(reload)

const TABS = [
  { value: 'dates', label: 'Listings & deadlines' },
  { value: 'orders', label: 'Orders' },
  { value: 'filing', label: 'Filing & service' },
  { value: 'file', label: 'Parties & details' },
] as const
const { tab, opened, show, startOn } = usePageTabs<(typeof TABS)[number]['value']>(
  () => props.id,
  () => [...TABS],
)

const listings = useTemplateRef('listings')
const orders = useTemplateRef('orders')
const filings = useTemplateRef('filings')
const service = useTemplateRef('service')
const addItems = [
  {
    label: 'Listing',
    icon: 'pi pi-calendar',
    command: () => startOn('dates', () => listings.value?.start()),
  },
  {
    label: 'Order',
    icon: 'pi pi-file-check',
    command: () => startOn('orders', () => orders.value?.start()),
  },
  {
    label: 'Filed document',
    icon: 'pi pi-upload',
    command: () => startOn('filing', () => filings.value?.start()),
  },
  {
    label: 'Service',
    icon: 'pi pi-send',
    command: () => startOn('filing', () => service.value?.start()),
  },
]
const addMenu = useTemplateRef('addMenu')
</script>

<template>
  <div class="record-page">
    <Message v-if="loadError" severity="error">{{ loadError }}</Message>
    <p v-else-if="!proceeding" class="hint">Loading…</p>

    <template v-if="proceeding">
      <header class="page-head">
        <div class="names">
          <RouterLink
            v-for="m in proceeding.matters.slice(0, 1)"
            :key="m.id"
            class="back"
            :to="{ name: 'matter', params: { id: m.matterId }, query: { tab: 'court' } }"
          >
            <i class="pi pi-arrow-left" aria-hidden="true" /> {{ m.matterNumber }} {{ m.title }}
          </RouterLink>
          <div class="title">
            <h1>{{ proceeding.title }}</h1>
            <Tag
              :value="labelOf(proceeding.status)"
              :severity="proceeding.status === 'active' ? 'info' : 'secondary'"
            />
          </div>
          <div class="hint">
            {{
              [proceeding.courtName, proceeding.registry, proceeding.fileNumber]
                .filter(Boolean)
                .join(' · ')
            }}
          </div>
        </div>
        <div v-if="canManage" class="actions">
          <Button
            label="Add"
            icon="pi pi-plus"
            aria-haspopup="true"
            aria-controls="proceeding-add"
            @click="(event) => addMenu?.toggle(event)"
          />
          <Menu id="proceeding-add" ref="addMenu" :model="addItems" popup />
        </div>
      </header>

      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

      <Tabs :key="proceeding.id" :value="tab" scrollable @update:value="show">
        <TabList>
          <Tab v-for="t in TABS" :key="t.value" :value="t.value">{{ t.label }}</Tab>
        </TabList>
        <TabPanels>
          <TabPanel value="dates">
            <div v-if="opened.has('dates')" class="card-stack">
              <ListingsPanel ref="listings" :proceeding="proceeding" :reload="reload" />
              <Card>
                <template #title>Deadlines</template>
                <template #content>
                  <ul class="list">
                    <li
                      v-for="d in proceeding.deadlines ?? []"
                      :key="d.id"
                      class="link"
                      @click="router.push({ name: 'deadline', params: { id: d.id } })"
                    >
                      <span class="grow">
                        {{ d.title }}
                        <span class="hint small"
                          >{{ whenOf(d.dueOn, d.dueTime, d.timezone) }} ·
                          {{ d.sourceReference }}</span
                        >
                      </span>
                      <Tag
                        v-if="deadlineBadge(d)"
                        :value="deadlineBadge(d)!.label"
                        :severity="deadlineBadge(d)!.severity"
                      />
                      <Tag
                        v-if="d.status === 'open' && !d.verified"
                        value="Not verified"
                        severity="warn"
                      />
                    </li>
                    <li v-if="!(proceeding.deadlines ?? []).length" class="hint">
                      No deadlines linked to this proceeding.
                    </li>
                  </ul>
                </template>
              </Card>
            </div>
          </TabPanel>

          <TabPanel value="orders">
            <OrdersPanel
              v-if="opened.has('orders')"
              ref="orders"
              :proceeding="proceeding"
              :reload="reload"
            />
          </TabPanel>

          <TabPanel value="filing">
            <div v-if="opened.has('filing')" class="card-stack">
              <FilingsPanel ref="filings" :proceeding="proceeding" :reload="reload" />
              <ServicePanel ref="service" :proceeding="proceeding" :reload="reload" />
            </div>
          </TabPanel>

          <TabPanel value="file">
            <div v-if="opened.has('file')" class="card-columns">
              <div class="card-stack">
                <PartiesPanel :proceeding="proceeding" :reload="reload" />
                <Card>
                  <template #title>Matters</template>
                  <template #content>
                    <ul class="list">
                      <li v-for="m in proceeding.matters" :key="m.id">
                        <RouterLink
                          :to="{ name: 'matter', params: { id: m.matterId } }"
                          class="grow"
                        >
                          {{ m.matterNumber }} {{ m.title }}
                        </RouterLink>
                        <Button
                          v-if="canManage && proceeding.matters.length > 1"
                          icon="pi pi-times"
                          text
                          size="small"
                          severity="secondary"
                          aria-label="Unlink matter"
                          @click="
                            confirmRemove(`the link to ${m.matterNumber}`, () => unlinkMatter(m.id))
                          "
                        />
                      </li>
                    </ul>
                  </template>
                </Card>
              </div>
              <ProceedingDetails :proceeding="proceeding" :reload="reload" />
            </div>
          </TabPanel>
        </TabPanels>
      </Tabs>
    </template>
  </div>
</template>

<style scoped src="../proceeding.css"></style>
