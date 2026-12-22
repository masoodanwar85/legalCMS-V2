<script setup lang="ts">
/** The rows of one sheet, what becomes of each, and the choice someone has about it. */
import { computed, ref } from 'vue'
import Column from 'primevue/column'
import DataTable from 'primevue/datatable'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import ToggleSwitch from 'primevue/toggleswitch'
import {
  OUTCOMES,
  choiceValue,
  choicesFor,
  needsAttention,
  type ImportRow,
  type Sheet,
} from '../api'

const props = defineProps<{
  title: string
  sheet: Sheet
  rows: ImportRow[]
  /** Choices made here and not saved yet, by row number. */
  pending: Record<string, string>
  disabled: boolean
}>()
const emit = defineEmits<{ choose: [row: number, value: string] }>()

const waiting = computed(() => props.rows.filter(needsAttention).length)
const everything = ref(false)
// A row just decided stays in view until the choices are saved.
const shown = computed(() =>
  everything.value || !waiting.value ? props.rows : props.rows.filter(needsAttention),
)
const valueOf = (line: ImportRow) => props.pending[line.row] ?? choiceValue(line)
</script>

<template>
  <section>
    <div class="head">
      <h2>{{ title }} ({{ rows.length }})</h2>
      <label v-if="waiting && waiting < rows.length" class="toggle">
        <ToggleSwitch v-model="everything" />
        Show every row, not only the {{ waiting }} that need you
      </label>
    </div>

    <DataTable
      :value="shown"
      data-key="row"
      paginator
      :always-show-paginator="false"
      :rows="25"
      :rows-per-page-options="[25, 100]"
    >
      <Column field="row" header="Row" style="width: 4rem" />
      <Column field="name" header="Name" />
      <Column header="Result" style="width: 9rem">
        <template #body="{ data }: { data: ImportRow }">
          <Tag :value="OUTCOMES[data.outcome].label" :severity="OUTCOMES[data.outcome].severity" />
        </template>
      </Column>
      <Column header="Details" style="min-width: 15rem">
        <template #body="{ data }: { data: ImportRow }">
          <ul class="said">
            <li v-for="problem in data.problems" :key="problem" class="problem">{{ problem }}</li>
            <li v-for="match in data.matches" :key="match.key">
              Looks like {{ match.label }}: {{ match.reasons.join(', ') }}
            </li>
            <li v-for="note in data.notes" :key="note" class="note">{{ note }}</li>
          </ul>
        </template>
      </Column>
      <Column header="What to do" style="width: 17rem; min-width: 14rem">
        <template #body="{ data }: { data: ImportRow }">
          <Select
            :model-value="valueOf(data)"
            :options="choicesFor(data, sheet)"
            option-label="label"
            option-value="value"
            placeholder="Choose"
            :disabled="disabled"
            :aria-label="`What to do with row ${data.row}, ${data.name}`"
            class="choice"
            @update:model-value="(value: string) => emit('choose', data.row, value)"
          />
        </template>
      </Column>
    </DataTable>
  </section>
</template>

<style scoped>
.head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 0.5rem 1rem;
}
h2 {
  margin: 0.5rem 0;
  font-size: 1.15rem;
}
.toggle {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.said {
  margin: 0;
  padding: 0;
  list-style: none;
}
.problem {
  color: var(--p-red-500);
}
.note {
  color: var(--p-text-muted-color);
}
.choice {
  width: 100%;
}
</style>
