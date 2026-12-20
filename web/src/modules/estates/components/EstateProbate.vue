<script setup lang="ts">
import { computed } from 'vue'
import Button from 'primevue/button'
import Card from 'primevue/card'
import Tag from 'primevue/tag'
import { RouterLink } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { labelOf } from '@/modules/billing/api'
import type { Estate } from '../api'
import type { FormSpec } from '../forms'
import {
  answerForm,
  deadlineForm,
  applicationForm,
  decideForm,
  grantForm,
  lodgeForm,
  requisitionForm,
} from '../estateForms'

/** The applications for a grant, what the court asked, and the grants made. */
const { estate } = defineProps<{ estate: Estate }>()
const emit = defineEmits<{ form: [FormSpec] }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('estates.manage'))
const canAddDeadline = computed(() => canManage.value && auth.can('calendar.manage'))
const severities: Record<string, string> = {
  granted: 'success',
  refused: 'danger',
  withdrawn: 'secondary',
}
</script>

<template>
  <Card>
    <template #title>Probate</template>
    <template #content>
      <p v-if="!estate.applications.length && !estate.grants.length" class="hint">
        No application or grant is recorded.
      </p>

      <section v-for="a in estate.applications" :key="a.id" class="entry">
        <strong>{{ labelOf(a.grantKind) }}</strong>
        <Tag :value="labelOf(a.status)" :severity="severities[a.status] ?? 'info'" />
        <div>
          {{ a.applicantNames }} · {{ a.courtName }}
          <template v-if="a.courtReference"> · {{ a.courtReference }}</template>
        </div>
        <div class="hint">
          <template v-if="a.noticePublishedOn">
            Notice published {{ a.noticePublishedOn }} {{ a.noticeReference }}.
          </template>
          <template v-if="a.lodgedOn">Lodged {{ a.lodgedOn }}.</template>
          <template v-if="a.decidedOn">
            {{ labelOf(a.status) }} {{ a.decidedOn }}. {{ a.outcomeNote }}
          </template>
          {{ a.note }}
        </div>

        <div v-for="q in a.requisitions" :key="q.id" class="question">
          <div>
            Asked {{ q.raisedOn
            }}<template v-if="q.respondBy">, respond by {{ q.respondBy }}</template
            >:
            <span class="long">{{ q.details }}</span>
          </div>
          <div v-if="q.deadlineId">
            <RouterLink :to="{ name: 'deadline', params: { id: q.deadlineId } }"
              >The deadline</RouterLink
            >
          </div>
          <div v-if="q.answeredOn">
            Answered {{ q.answeredOn }}: <span class="long">{{ q.answer }}</span>
          </div>
          <div v-else-if="canManage">
            <Button label="Answer" size="small" text @click="emit('form', answerForm(q))" />
            <Button
              v-if="q.respondBy && !q.deadlineId && canAddDeadline"
              label="Add a deadline"
              size="small"
              text
              @click="emit('form', deadlineForm(estate, q))"
            />
            <Button
              label="Change"
              size="small"
              text
              severity="secondary"
              @click="emit('form', requisitionForm(a.id, q))"
            />
          </div>
        </div>

        <div v-if="canManage && (a.status === 'preparing' || a.status === 'lodged')" class="row">
          <Button
            v-if="a.status === 'preparing'"
            label="Lodged"
            size="small"
            text
            @click="emit('form', lodgeForm(a))"
          />
          <Button
            v-else
            label="Court asked something"
            size="small"
            text
            @click="emit('form', requisitionForm(a.id))"
          />
          <Button
            label="Change"
            size="small"
            text
            severity="secondary"
            @click="emit('form', applicationForm(estate, a))"
          />
          <Button
            label="Refused or withdrawn"
            size="small"
            text
            severity="secondary"
            @click="emit('form', decideForm(a))"
          />
        </div>
      </section>

      <section v-for="g in estate.grants" :key="g.id" class="entry">
        <strong>Grant: {{ labelOf(g.grantKind) }}</strong>
        <div>
          To {{ g.grantedTo }} on {{ g.grantedOn }} · {{ g.courtName }}
          <template v-if="g.grantReference"> · {{ g.grantReference }}</template>
        </div>
        <div v-if="g.note" class="hint">{{ g.note }}</div>
        <Button
          v-if="canManage"
          label="Change"
          size="small"
          text
          severity="secondary"
          @click="emit('form', grantForm(estate, g))"
        />
      </section>

      <div v-if="canManage" class="row">
        <Button
          label="New application"
          icon="pi pi-plus"
          text
          @click="emit('form', applicationForm(estate))"
        />
        <Button
          label="Record a grant"
          icon="pi pi-plus"
          text
          @click="emit('form', grantForm(estate))"
        />
      </div>
    </template>
  </Card>
</template>

<style scoped>
.entry {
  padding: 0.5rem 0;
  border-bottom: 1px solid var(--p-content-border-color);
}
.entry strong {
  margin-right: 0.5rem;
}
.question {
  margin: 0.5rem 0 0 1rem;
}
.long {
  white-space: pre-wrap;
}
.hint {
  color: var(--p-text-muted-color);
}
.row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem;
}
</style>
