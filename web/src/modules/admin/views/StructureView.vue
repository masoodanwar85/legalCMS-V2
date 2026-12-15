<script setup lang="ts">
import { computed } from 'vue'
import { useAuthStore } from '@/stores/auth'
import ReferenceList from '../components/ReferenceList.vue'

const auth = useAuthStore()
const canManage = computed(() => auth.can('firm.structure.manage'))
</script>

<template>
  <div class="page">
    <h1>Offices &amp; teams</h1>
    <div class="lists">
      <ReferenceList
        kind="offices"
        title="Offices"
        singular="office"
        with-address
        :can-manage="canManage"
      />
      <ReferenceList
        kind="departments"
        title="Departments"
        singular="department"
        :can-manage="canManage"
      />
      <ReferenceList
        kind="job-titles"
        title="Job titles"
        singular="job title"
        :can-manage="canManage"
      />
    </div>
  </div>
</template>

<style scoped>
h1 {
  margin: 0 0 1rem;
  font-size: 1.5rem;
}
.lists {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}
</style>
