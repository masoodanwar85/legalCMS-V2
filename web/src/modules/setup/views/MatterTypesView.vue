<script setup lang="ts">
import { computed, ref } from 'vue'
import { useAuthStore } from '@/stores/auth'
import ClassificationList from '../components/ClassificationList.vue'
import type { ClassificationRecord } from '../api'

const auth = useAuthStore()
const canManage = computed(() => auth.can('setup.manage'))

const area = ref<ClassificationRecord | null>(null)
const type = ref<ClassificationRecord | null>(null)
</script>

<template>
  <div class="page">
    <h1>Matter types</h1>
    <p class="intro">
      A practice area is a broad field of work; a matter type is a specific service in it; a subtype
      is an optional refinement. Choose a row to see what sits under it.
    </p>
    <div class="levels">
      <ClassificationList
        kind="practice-areas"
        title="Practice areas"
        singular="practice area"
        :can-manage="canManage"
        @select="area = $event"
      />
      <ClassificationList
        kind="matter-types"
        :title="area ? `Matter types in ${area.name}` : 'Matter types'"
        singular="matter type"
        :can-manage="canManage"
        :parent-id="area?.id ?? null"
        needs-parent="Choose a practice area to see its matter types."
        @select="type = $event"
      />
      <ClassificationList
        kind="matter-subtypes"
        :title="type ? `Subtypes of ${type.name}` : 'Subtypes'"
        singular="subtype"
        :can-manage="canManage"
        :parent-id="type?.id ?? null"
        needs-parent="Choose a matter type to see its subtypes."
      />
    </div>
  </div>
</template>

<style scoped>
h1 {
  margin: 0 0 0.5rem;
  font-size: 1.5rem;
}
.intro {
  margin: 0 0 1rem;
  color: var(--p-text-muted-color);
}
.levels {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(22rem, 1fr));
  gap: 1rem;
  align-items: start;
}
</style>
