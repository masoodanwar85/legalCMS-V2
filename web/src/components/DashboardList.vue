<script setup lang="ts">
import type { RouteLocationRaw } from 'vue-router'
import Tag from 'primevue/tag'

/** The first few rows of a dashboard box, and how many more there are. */
export interface DashboardRow {
  key: number
  to: RouteLocationRaw
  title: string
  /** When, and which matter or court. */
  detail: string
  tags: { label: string; severity: string }[]
}

defineProps<{ rows: DashboardRow[]; total: number; empty: string }>()
</script>

<template>
  <p v-if="!rows.length" class="hint">{{ empty }}</p>
  <ul v-else>
    <li v-for="row in rows" :key="row.key">
      <RouterLink :to="row.to">
        <span class="text">
          <span class="title">{{ row.title }}</span>
          <span class="hint">{{ row.detail }}</span>
        </span>
        <Tag v-for="tag in row.tags" :key="tag.label" :value="tag.label" :severity="tag.severity" />
      </RouterLink>
    </li>
  </ul>
  <p v-if="total > rows.length" class="hint">and {{ total - rows.length }} more</p>
</template>

<style scoped>
ul {
  list-style: none;
  margin: 0;
  padding: 0;
}
li {
  border-bottom: 1px solid var(--p-content-border-color);
}
li a {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.25rem 0.5rem;
  padding: 0.5rem 0;
  color: inherit;
  text-decoration: none;
}
li a:hover {
  background: var(--p-content-hover-background);
}
/* Tags drop below the text when there is no room, so a title is never cut short. */
.text {
  flex: 1 1 13rem;
  min-width: 0;
  display: flex;
  flex-direction: column;
}
.text .hint {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.title {
  font-weight: 500;
}
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
p {
  margin: 0.5rem 0 0;
}
</style>
