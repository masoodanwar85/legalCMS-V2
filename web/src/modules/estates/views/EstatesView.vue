<script setup lang="ts">
import { RouterLink } from 'vue-router'
import Column from 'primevue/column'
import EstateRegister from '../components/EstateRegister.vue'
import { listEstates } from '../api'
</script>

<template>
  <EstateRegister
    title="Estates"
    intro="Estates of people who have died. To start one, open the matter and use its Wills and estate card."
    search-for="Name or matter"
    :source="listEstates"
  >
    <Column header="Estate of">
      <template #body="{ data }">
        <RouterLink :to="{ name: 'estate', params: { id: data.id } }">
          {{ data.deceasedName }}
        </RouterLink>
      </template>
    </Column>
    <Column field="dateOfDeath" header="Died" />
    <Column header="Matters">
      <template #body="{ data }">
        <div v-for="m in data.matters" :key="m.id">
          <RouterLink :to="{ name: 'matter', params: { id: m.id } }">{{
            m.matterNumber
          }}</RouterLink>
          {{ m.title }}
        </div>
      </template>
    </Column>
  </EstateRegister>
</template>
