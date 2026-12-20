<script setup lang="ts">
import { ref } from 'vue'
import AutoComplete, { type AutoCompleteCompleteEvent } from 'primevue/autocomplete'
import type { Choice, Picked } from '../forms'

/** Search and choose. What is typed stays as text, which a person's name may be. */
const props = defineProps<{
  search: (q: string) => Promise<Choice[]>
  invalid?: boolean
  disabled?: boolean
  inputId?: string
  ariaLabel?: string
}>()
const model = defineModel<Picked>({ required: true })

const suggestions = ref<Choice[]>([])

async function complete(event: AutoCompleteCompleteEvent) {
  try {
    suggestions.value = await props.search(event.query)
  } catch {
    // No permission to search, or no connection: a name can still be typed.
    suggestions.value = []
  }
}
</script>

<template>
  <AutoComplete
    v-model="model"
    :suggestions="suggestions"
    option-label="label"
    :invalid="invalid"
    :disabled="disabled"
    :input-id="inputId"
    :aria-label="ariaLabel"
    :show-empty-message="false"
    fluid
    @complete="complete"
  />
</template>
