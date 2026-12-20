<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import Card from 'primevue/card'
import Button from 'primevue/button'
import InputText from 'primevue/inputtext'
import InputNumber from 'primevue/inputnumber'
import Select from 'primevue/select'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useAuthStore } from '@/stores/auth'
import { messageOf } from '@/modules/admin/errors'
import { listClassification, type ClassificationRecord } from '@/modules/setup/api'
import {
  FIELD_TYPES,
  choicesOf,
  createSetup,
  deleteSetup,
  keyFromLabel,
  labelOf,
  listSetup,
  splitChoices,
  updateSetup,
  type CustomField,
  type FieldType,
  type MatterGroup,
  type RetentionRule,
  type SetupKind,
  type Stage,
} from '../api'

/**
 * The firm's matter setup: stages (for every matter, or one matter type),
 * reporting groups, retention periods, and custom fields. A field's key is fixed once made; a
 * field already holding values can be switched off but not deleted.
 */
const auth = useAuthStore()
const canManage = computed(() => auth.can('setup.manage'))

const stages = ref<Stage[]>([])
const groups = ref<MatterGroup[]>([])
const fields = ref<CustomField[]>([])
const rules = ref<RetentionRule[]>([])
const types = ref<ClassificationRecord[]>([])
const failure = ref<string | null>(null)

const typeName = (id: number | '') =>
  id === '' ? 'All matters' : (types.value.find((t) => t.id === id)?.name ?? `Type ${id}`)
const typeOptions = computed(() => [
  { label: 'All matters', value: 0 },
  ...types.value.map((t) => ({ label: t.name, value: t.id })),
])
const fieldTypeOptions = FIELD_TYPES.map((t) => ({ label: labelOf(t), value: t }))

const sortedStages = computed(() =>
  [...stages.value].sort(
    (a, b) =>
      typeName(a.matterTypeId).localeCompare(typeName(b.matterTypeId)) || a.sortOrder - b.sortOrder,
  ),
)

async function load() {
  failure.value = null
  try {
    const [s, g, f, r, t] = await Promise.all([
      listSetup<Stage>('matter-stages'),
      listSetup<MatterGroup>('matter-groups'),
      listSetup<CustomField>('matter-custom-fields'),
      listSetup<RetentionRule>('retention-rules'),
      listClassification('matter-types'),
    ])
    stages.value = s
    groups.value = g
    fields.value = f
    rules.value = r
    types.value = t
  } catch (e) {
    failure.value = messageOf(e)
  }
}

async function run(step: () => Promise<unknown>) {
  failure.value = null
  try {
    await step()
    await load()
  } catch (e) {
    failure.value = messageOf(e)
  }
}

const remove = (kind: SetupKind, id: number) => run(() => deleteSetup(kind, id))
const toggle = (kind: SetupKind, row: { id: number; isActive: boolean; version: number }) =>
  run(() => updateSetup(kind, row.id, { isActive: !row.isActive, version: row.version }))

// ---- new rows ---------------------------------------------------------------------

const stage = reactive({ name: '', matterTypeId: 0, sortOrder: 0 })
const addStage = () =>
  run(async () => {
    await createSetup('matter-stages', { ...stage })
    stage.name = ''
    stage.sortOrder += 10
  })

const group = reactive({ name: '', description: '' })
const addGroup = () =>
  run(async () => {
    await createSetup('matter-groups', { ...group })
    group.name = ''
    group.description = ''
  })

const restOfMatters = (id: number | '') => (id === '' ? 'Every other matter' : typeName(id))
const rule = reactive({
  id: 0,
  version: 0,
  matterTypeId: 0,
  years: null as number | null,
  permanent: false,
  source: '',
})
/** Types with a rule already have theirs to edit, so only the others are offered. */
const ruleOptions = computed(() =>
  [
    { label: restOfMatters(''), value: 0 },
    ...types.value.map((t) => ({ label: t.name, value: t.id })),
  ].filter((o) => !rules.value.some((r) => Number(r.matterTypeId) === o.value)),
)
function editRule(from: RetentionRule | null) {
  Object.assign(rule, {
    id: from?.id ?? 0,
    version: from?.version ?? 0,
    matterTypeId: Number(from?.matterTypeId ?? ruleOptions.value[0]?.value ?? 0),
    years: from?.years || null,
    permanent: from?.years === '',
    source: from?.source ?? '',
  })
}
const saveRule = () =>
  run(async () => {
    const period = {
      years: rule.permanent ? '' : rule.years,
      permanent: rule.permanent,
      source: rule.source,
    }
    if (rule.id) {
      await updateSetup('retention-rules', rule.id, { ...period, version: rule.version })
    } else {
      await createSetup('retention-rules', { ...period, matterTypeId: rule.matterTypeId })
    }
    rules.value = await listSetup<RetentionRule>('retention-rules')
    editRule(null)
  })
const removeRule = async (id: number) => {
  await remove('retention-rules', id)
  editRule(null)
}

const field = reactive({
  label: '',
  fieldKey: '',
  fieldType: 'text' as FieldType,
  matterTypeId: 0,
  choicesText: '',
  isRequired: false,
  sortOrder: 0,
})
const keyTouched = ref(false)
function onLabel() {
  if (!keyTouched.value) field.fieldKey = keyFromLabel(field.label)
}
const addField = () =>
  run(async () => {
    await createSetup('matter-custom-fields', {
      label: field.label,
      fieldKey: field.fieldKey,
      fieldType: field.fieldType,
      matterTypeId: field.matterTypeId,
      choices: field.fieldType === 'choice' ? splitChoices(field.choicesText) : [],
      isRequired: field.isRequired,
      sortOrder: field.sortOrder,
    })
    field.label = ''
    field.fieldKey = ''
    field.choicesText = ''
    field.isRequired = false
    keyTouched.value = false
  })

onMounted(async () => {
  await load()
  editRule(null)
})
</script>

<template>
  <div class="page">
    <h1>Matter stages and fields</h1>
    <Message v-if="failure" severity="error" @close="failure = null">{{ failure }}</Message>

    <div class="cards">
      <Card>
        <template #title>Stages</template>
        <template #subtitle>Where a matter is up to. A stage can be for one matter type.</template>
        <template #content>
          <ul class="list">
            <li v-for="s in sortedStages" :key="s.id">
              <strong>{{ s.name }}</strong>
              <span class="hint">{{ typeName(s.matterTypeId) }} · {{ s.sortOrder }}</span>
              <Tag v-if="!s.isActive" value="Off" severity="secondary" />
              <template v-if="canManage">
                <Button
                  :label="s.isActive ? 'Switch off' : 'Switch on'"
                  text
                  size="small"
                  @click="toggle('matter-stages', s)"
                />
                <Button
                  icon="pi pi-trash"
                  text
                  size="small"
                  severity="danger"
                  :aria-label="`Delete ${s.name}`"
                  @click="remove('matter-stages', s.id)"
                />
              </template>
            </li>
            <li v-if="!stages.length" class="hint">No stages yet.</li>
          </ul>
          <form v-if="canManage" class="row" @submit.prevent="addStage">
            <InputText v-model="stage.name" placeholder="Stage name" aria-label="Stage name" />
            <Select
              v-model="stage.matterTypeId"
              :options="typeOptions"
              option-label="label"
              option-value="value"
              aria-label="Matter type"
            />
            <InputNumber v-model="stage.sortOrder" :min="0" aria-label="Order" class="order" />
            <Button type="submit" label="Add stage" size="small" :disabled="!stage.name" />
          </form>
        </template>
      </Card>

      <Card>
        <template #title>Groups</template>
        <template #subtitle
          >For reporting matters together, such as a referrer or a project.</template
        >
        <template #content>
          <ul class="list">
            <li v-for="g in groups" :key="g.id">
              <strong>{{ g.name }}</strong>
              <span v-if="g.description" class="hint">{{ g.description }}</span>
              <Button
                v-if="canManage"
                icon="pi pi-trash"
                text
                size="small"
                severity="danger"
                :aria-label="`Delete ${g.name}`"
                @click="remove('matter-groups', g.id)"
              />
            </li>
            <li v-if="!groups.length" class="hint">No groups yet.</li>
          </ul>
          <form v-if="canManage" class="row" @submit.prevent="addGroup">
            <InputText v-model="group.name" placeholder="Group name" aria-label="Group name" />
            <InputText
              v-model="group.description"
              placeholder="Description"
              aria-label="Description"
            />
            <Button type="submit" label="Add group" size="small" :disabled="!group.name" />
          </form>
        </template>
      </Card>

      <Card class="wide">
        <template #title>Keeping closed files</template>
        <template #subtitle>
          How long the firm keeps a file after its matter closes. No period is suggested here: check
          what the law and your insurer require first.
        </template>
        <template #content>
          <ul class="list">
            <li v-for="r in rules" :key="r.id">
              <strong>{{ restOfMatters(r.matterTypeId) }}</strong>
              <span>{{ r.years === '' ? 'Permanently' : `${r.years} years` }}</span>
              <span class="hint">{{ r.source }}</span>
              <template v-if="canManage">
                <Button
                  label="Edit"
                  text
                  size="small"
                  :aria-label="`Edit the period for ${restOfMatters(r.matterTypeId)}`"
                  @click="editRule(r)"
                />
                <Button
                  icon="pi pi-trash"
                  text
                  size="small"
                  severity="danger"
                  :aria-label="`Delete the period for ${restOfMatters(r.matterTypeId)}`"
                  @click="removeRule(r.id)"
                />
              </template>
            </li>
            <li v-if="!rules.length" class="hint">No periods yet.</li>
          </ul>
          <form
            v-if="canManage && (rule.id || ruleOptions.length)"
            class="row"
            @submit.prevent="saveRule"
          >
            <strong v-if="rule.id">{{ restOfMatters(rule.matterTypeId || '') }}</strong>
            <Select
              v-else
              v-model="rule.matterTypeId"
              :options="ruleOptions"
              option-label="label"
              option-value="value"
              aria-label="Files of"
            />
            <InputNumber
              v-model="rule.years"
              :min="1"
              :max="100"
              :disabled="rule.permanent"
              placeholder="Years"
              aria-label="Years"
              class="order"
            />
            <label class="check">
              <Checkbox v-model="rule.permanent" binary />
              Permanently
            </label>
            <InputText
              v-model="rule.source"
              maxlength="500"
              placeholder="Where this period comes from"
              aria-label="Where this period comes from"
            />
            <Button
              type="submit"
              :label="rule.id ? 'Save period' : 'Add period'"
              size="small"
              :disabled="!rule.source.trim() || (!rule.permanent && !rule.years)"
            />
            <Button
              v-if="rule.id"
              label="Cancel"
              text
              size="small"
              severity="secondary"
              @click="editRule(null)"
            />
          </form>
        </template>
      </Card>

      <Card class="wide">
        <template #title>Custom fields</template>
        <template #subtitle>
          Extra details kept on a matter. A field with values can be switched off, not deleted.
        </template>
        <template #content>
          <ul class="list">
            <li v-for="f in fields" :key="f.id">
              <strong>{{ f.label }}</strong>
              <code>{{ f.fieldKey }}</code>
              <span class="hint">
                {{ labelOf(f.fieldType) }} · {{ typeName(f.matterTypeId) }}
                <template v-if="f.fieldType === 'choice'">
                  · {{ choicesOf(f).join(', ') }}</template
                >
              </span>
              <Tag v-if="f.isRequired" value="Required" severity="info" />
              <Tag v-if="!f.isActive" value="Off" severity="secondary" />
              <template v-if="canManage">
                <Button
                  :label="f.isActive ? 'Switch off' : 'Switch on'"
                  text
                  size="small"
                  @click="toggle('matter-custom-fields', f)"
                />
                <Button
                  icon="pi pi-trash"
                  text
                  size="small"
                  severity="danger"
                  :aria-label="`Delete ${f.label}`"
                  @click="remove('matter-custom-fields', f.id)"
                />
              </template>
            </li>
            <li v-if="!fields.length" class="hint">No custom fields yet.</li>
          </ul>
          <form v-if="canManage" class="row" @submit.prevent="addField">
            <InputText
              v-model="field.label"
              placeholder="Label"
              aria-label="Label"
              @input="onLabel"
            />
            <InputText
              v-model="field.fieldKey"
              placeholder="key"
              aria-label="Key"
              @input="keyTouched = true"
            />
            <Select
              v-model="field.fieldType"
              :options="fieldTypeOptions"
              option-label="label"
              option-value="value"
              aria-label="Type"
            />
            <Select
              v-model="field.matterTypeId"
              :options="typeOptions"
              option-label="label"
              option-value="value"
              aria-label="Matter type"
            />
            <InputText
              v-if="field.fieldType === 'choice'"
              v-model="field.choicesText"
              placeholder="Choices, comma separated"
              aria-label="Choices"
            />
            <label class="check">
              <Checkbox v-model="field.isRequired" binary />
              Required
            </label>
            <Button
              type="submit"
              label="Add field"
              size="small"
              :disabled="!field.label || !field.fieldKey"
            />
          </form>
        </template>
      </Card>
    </div>
  </div>
</template>

<style scoped>
h1 {
  margin: 0 0 1rem;
  font-size: 1.5rem;
}
.cards {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(24rem, 1fr));
  gap: 1rem;
  align-items: start;
}
.wide {
  grid-column: 1 / -1;
}
.hint {
  color: var(--p-text-muted-color);
}
.list {
  list-style: none;
  padding: 0;
  margin: 0 0 1rem;
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.list li,
.row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.order {
  width: 6rem;
}
.order :deep(input) {
  width: 6rem;
}
.check {
  display: flex;
  align-items: center;
  gap: 0.25rem;
}
</style>
