<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import Select from 'primevue/select'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { useChanges } from '../useChanges'
import {
  FILED_BY,
  FILING_METHODS,
  FILING_STATUSES,
  createFiling,
  deleteFiling,
  labelOf,
  updateFiling,
  type Filing,
  type FilingStatus,
  type Proceeding,
} from '../api'

/** What was lodged with the court, by whom and how. */
const props = defineProps<{ proceeding: Proceeding; reload: () => Promise<void> }>()

const auth = useAuthStore()
const canManage = computed(() => auth.can('proceedings.manage'))
const { clear, busy, failure, errors, run, confirmRemove } = useChanges(() => props.reload())

const options = <T extends string>(values: T[]) =>
  values.map((value) => ({ label: labelOf(value), value }))
const filedByOptions = options(FILED_BY)
const filingMethodOptions = options(FILING_METHODS)
const filingStatusOptions = options(FILING_STATUSES)

const adding = ref(false)
const form = reactive({
  documentTitle: '',
  filedBy: 'us' as Filing['filedBy'],
  filingMethod: 'online' as Filing['filingMethod'],
  status: 'lodged' as FilingStatus,
  lodgedOn: '',
  courtReference: '',
})

function start() {
  clear()
  Object.assign(form, {
    documentTitle: '',
    filedBy: 'us',
    filingMethod: 'online',
    status: 'lodged',
    lodgedOn: '',
    courtReference: '',
  })
  adding.value = true
}
defineExpose({ start })

async function add() {
  if (await run(() => createFiling({ ...form, proceedingId: props.proceeding.id })))
    adding.value = false
}

const setFilingStatus = (found: Filing, status: FilingStatus) =>
  run(() => updateFiling(found.id, { status, version: found.version }))
</script>

<template>
  <Card>
    <template #title>
      <div class="card-head">
        <span>Filed documents</span>
        <div v-if="canManage && !adding" class="actions">
          <Button label="Add filed document" size="small" @click="start" />
        </div>
      </div>
    </template>
    <template #content>
      <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>
      <form v-if="adding" class="grid" @submit.prevent="add">
        <label class="wide">
          Document
          <InputText v-model="form.documentTitle" :invalid="!!errors.documentTitle" />
          <small v-if="errors.documentTitle" class="error">{{
            errors.documentTitle
          }}</small> </label
        ><label>
          Filed by
          <Select
            v-model="form.filedBy"
            :options="filedByOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Method
          <Select
            v-model="form.filingMethod"
            :options="filingMethodOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Status
          <Select
            v-model="form.status"
            :options="filingStatusOptions"
            option-label="label"
            option-value="value"
          /> </label
        ><label>
          Lodged on
          <InputText v-model="form.lodgedOn" type="date" :invalid="!!errors.lodgedOn" />
          <small v-if="errors.lodgedOn" class="error">{{ errors.lodgedOn }}</small> </label
        ><label>
          Court reference
          <InputText v-model="form.courtReference" :invalid="!!errors.courtReference" />
          <small v-if="errors.courtReference" class="error">{{ errors.courtReference }}</small>
        </label>
        <div class="wide row">
          <Button
            type="submit"
            label="Add"
            size="small"
            :loading="busy"
            :disabled="!form.documentTitle.trim()"
          />
          <Button label="Cancel" size="small" text severity="secondary" @click="adding = false" />
        </div>
      </form>
      <ul class="list">
        <li v-for="f in proceeding.filings ?? []" :key="f.id">
          <span class="grow">
            {{ f.documentTitle }}
            <span class="hint small">
              {{
                [
                  `by ${labelOf(f.filedBy)}`,
                  labelOf(f.filingMethod),
                  f.lodgedOn && `lodged ${f.lodgedOn}`,
                  f.courtReference,
                ]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </span>
          <Select
            v-if="canManage"
            :model-value="f.status"
            :options="filingStatusOptions"
            option-label="label"
            option-value="value"
            size="small"
            aria-label="Status"
            @update:model-value="(v: FilingStatus) => setFilingStatus(f, v)"
          />
          <Tag v-else :value="labelOf(f.status)" />
          <Button
            v-if="canManage"
            icon="pi pi-times"
            text
            size="small"
            severity="secondary"
            aria-label="Remove filing"
            @click="confirmRemove(f.documentTitle, () => deleteFiling(f.id))"
          />
        </li>
        <li v-if="!(proceeding.filings ?? []).length" class="hint">Nothing filed yet.</li>
      </ul>
    </template>
  </Card>
</template>

<style scoped src="../proceeding.css"></style>
