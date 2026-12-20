<script setup lang="ts">
import { RouterLink } from 'vue-router'
import Column from 'primevue/column'
import Tag from 'primevue/tag'
import { labelOf } from '@/modules/billing/api'
import EstateRegister from '../components/EstateRegister.vue'
import { choicesOf } from '../forms'
import { WILL_STATUSES, listWills } from '../api'
</script>

<template>
  <EstateRegister
    title="Wills"
    intro="Wills and codicils the firm has prepared. To prepare one, open the client’s matter and use its Wills and estate card."
    search-for="Name or matter"
    :source="listWills"
    :statuses="choicesOf(WILL_STATUSES)"
  >
    <Column header="Will of">
      <template #body="{ data }">
        <RouterLink :to="{ name: 'will', params: { id: data.id } }">
          {{ data.testatorName }}
        </RouterLink>
      </template>
    </Column>
    <Column header="Kind">
      <template #body="{ data }">{{ labelOf(data.kind) }}</template>
    </Column>
    <Column header="Matter">
      <template #body="{ data }">
        <RouterLink :to="{ name: 'matter', params: { id: data.matterId } }">
          {{ data.matterNumber }}
        </RouterLink>
        {{ data.matterTitle }}
      </template>
    </Column>
    <Column header="Status">
      <template #body="{ data }">
        <Tag
          :value="labelOf(data.status)"
          :severity="data.status === 'signed' ? 'success' : 'secondary'"
        />
      </template>
    </Column>
    <Column field="signedOn" header="Signed" />
  </EstateRegister>
</template>
