<script setup lang="ts">
import Button from 'primevue/button'
import Select from 'primevue/select'

/** One box a person: pick someone on the matter, or type anybody else. */
const people = defineModel<string[]>({ required: true })
defineProps<{ label: string; choices: string[]; invalid?: boolean }>()

const put = (at: number, value: string | null) => {
  people.value = people.value.map((old, i) => (i === at ? (value ?? '') : old))
}
const drop = (at: number) => {
  people.value = people.value.filter((_, i) => i !== at)
}
</script>

<template>
  <div class="people" role="group" :aria-label="label">
    <span>{{ label }}</span>
    <div v-for="(one, i) in people" :key="i" class="one">
      <Select
        :model-value="one"
        :options="choices"
        editable
        placeholder="Choose, or type a name or address"
        :aria-label="`${label} ${i + 1}`"
        :invalid="invalid"
        @update:model-value="(value: string | null) => put(i, value)"
      />
      <Button
        v-if="people.length > 1"
        icon="pi pi-times"
        text
        size="small"
        severity="secondary"
        :aria-label="`Remove ${one || 'this person'}`"
        @click="drop(i)"
      />
    </div>
    <Button
      class="more"
      label="Add another"
      icon="pi pi-plus"
      text
      size="small"
      :aria-label="`${label}: add another`"
      @click="people = [...people, '']"
    />
  </div>
</template>

<style scoped>
.people {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}
.one {
  display: flex;
  gap: 0.25rem;
}
.one > :first-child {
  flex: 1;
  min-width: 0;
}
.one :deep(input) {
  font: inherit;
}
.more {
  align-self: flex-start;
}
</style>
