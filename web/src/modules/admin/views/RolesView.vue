<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Textarea from 'primevue/textarea'
import Checkbox from 'primevue/checkbox'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import { useConfirm } from 'primevue/useconfirm'
import { useAuthStore } from '@/stores/auth'
import {
  createRole,
  deleteRole,
  listPermissions,
  listRoles,
  updateRole,
  type Permission,
  type Role,
  type RoleInput,
} from '../api'
import { fieldErrorsOf, isStale, messageOf } from '../errors'

const auth = useAuthStore()
const toast = useToast()
const confirm = useConfirm()

const roles = ref<Role[]>([])
const catalogue = ref<Permission[]>([])
const loading = ref(false)
const failure = ref<string | null>(null)

const canCreate = computed(() => auth.can('roles.create'))
const canUpdate = computed(() => auth.can('roles.update'))
const canDelete = computed(() => auth.can('roles.delete'))

/** The catalogue grouped for the dialog: users, roles, firm, then modules. */
const groups = computed(() => {
  const byGroup = new Map<string, Permission[]>()
  for (const p of catalogue.value) {
    byGroup.set(p.group, [...(byGroup.get(p.group) ?? []), p])
  }
  return [...byGroup.entries()].map(([name, permissions]) => ({ name, permissions }))
})

async function load() {
  loading.value = true
  failure.value = null
  try {
    ;[roles.value, catalogue.value] = await Promise.all([listRoles(), listPermissions()])
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

onMounted(load)

// ---- the create / edit dialog -------------------------------------------

const dialogOpen = ref(false)
const editing = ref<Role | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
/** The banner only when no message has a field of its own to sit beside. */
const showFormError = computed(() => !!formError.value && !Object.keys(fieldErrors.value).length)
const form = reactive<Required<Omit<RoleInput, 'version'>>>({
  name: '',
  description: '',
  permissions: [],
})
const locked = computed(() => editing.value?.protected === true)

function openCreate() {
  editing.value = null
  Object.assign(form, { name: '', description: '', permissions: [] })
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

function openEdit(role: Role) {
  editing.value = role
  Object.assign(form, {
    name: role.name,
    description: role.description,
    permissions: [...role.permissions],
  })
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  // The owner's set is not editable, so it is not sent.
  const input: RoleInput = locked.value
    ? { name: form.name, description: form.description }
    : { ...form }
  try {
    if (editing.value) {
      // The version it was opened at, so a save made in the meantime by
      // someone else is refused instead of silently overwritten.
      await updateRole(editing.value.id, { ...input, version: editing.value.version })
      toast.add({ severity: 'success', summary: 'Role updated', detail: form.name, life: 3000 })
    } else {
      await createRole(input)
      toast.add({ severity: 'success', summary: 'Role created', detail: form.name, life: 3000 })
    }
    dialogOpen.value = false
    await load()
  } catch (e) {
    if (isStale(e)) {
      dialogOpen.value = false
      toast.add({ severity: 'warn', summary: 'Not saved', detail: messageOf(e), life: 6000 })
      await load()
      return
    }
    formError.value = messageOf(e)
    fieldErrors.value = fieldErrorsOf(e)
  } finally {
    saving.value = false
  }
}

function askDelete(role: Role) {
  confirm.require({
    header: 'Delete role',
    message:
      role.userCount > 0
        ? `Delete “${role.name}”? ${role.userCount} user(s) will lose it.`
        : `Delete “${role.name}”?`,
    icon: 'pi pi-exclamation-triangle',
    rejectProps: { label: 'Cancel', severity: 'secondary', text: true },
    acceptProps: { label: 'Delete', severity: 'danger' },
    accept: async () => {
      try {
        await deleteRole(role.id)
        toast.add({ severity: 'success', summary: 'Role deleted', detail: role.name, life: 3000 })
        await load()
      } catch (e) {
        toast.add({ severity: 'error', summary: 'Not deleted', detail: messageOf(e), life: 5000 })
      }
    },
  })
}
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Roles</h1>
      <Button v-if="canCreate" label="New role" icon="pi pi-plus" @click="openCreate" />
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable :value="roles" :loading="loading" data-key="id">
      <Column header="Role">
        <template #body="{ data }">
          <div class="role-name">
            {{ (data as Role).name }}
            <Tag v-if="(data as Role).protected" value="protected" severity="info" />
          </div>
          <small class="muted">{{ (data as Role).description }}</small>
        </template>
      </Column>
      <Column header="Permissions">
        <template #body="{ data }">
          {{ (data as Role).permissions.length }} of {{ catalogue.length }}
        </template>
      </Column>
      <Column field="userCount" header="Users" />
      <Column v-if="canUpdate || canDelete" header="" class="actions">
        <template #body="{ data }">
          <Button
            v-if="canUpdate"
            icon="pi pi-pencil"
            text
            rounded
            :aria-label="`Edit ${(data as Role).name}`"
            @click="openEdit(data as Role)"
          />
          <Button
            v-if="canDelete && !(data as Role).protected"
            icon="pi pi-trash"
            text
            rounded
            severity="danger"
            :aria-label="`Delete ${(data as Role).name}`"
            @click="askDelete(data as Role)"
          />
        </template>
      </Column>
    </DataTable>

    <Dialog
      v-model:visible="dialogOpen"
      modal
      :header="editing ? 'Edit role' : 'New role'"
      :style="{ width: '40rem' }"
    >
      <form class="form" @submit.prevent="save">
        <Message v-if="showFormError" severity="error">{{ formError }}</Message>

        <label for="r-name">Name</label>
        <InputText id="r-name" v-model="form.name" :invalid="!!fieldErrors.name" required />
        <small v-if="fieldErrors.name" class="field-error">{{ fieldErrors.name }}</small>

        <label for="r-description">Description</label>
        <Textarea id="r-description" v-model="form.description" rows="2" auto-resize />
        <small v-if="fieldErrors.description" class="field-error">
          {{ fieldErrors.description }}
        </small>

        <label>Permissions</label>
        <Message v-if="locked" severity="info" size="small">
          The owner role always holds every permission.
        </Message>
        <small v-if="fieldErrors.permissions" class="field-error">{{
          fieldErrors.permissions
        }}</small>
        <fieldset v-for="group in groups" :key="group.name" class="group">
          <legend>{{ group.name }}</legend>
          <div v-for="p in group.permissions" :key="p.slug" class="permission">
            <Checkbox
              v-model="form.permissions"
              :input-id="`p-${p.slug}`"
              :value="p.slug"
              :disabled="locked"
            />
            <label :for="`p-${p.slug}`">
              {{ p.name }}
              <small class="muted">{{ p.description }}</small>
            </label>
          </div>
        </fieldset>

        <div class="buttons">
          <Button label="Cancel" severity="secondary" text @click="dialogOpen = false" />
          <Button type="submit" :label="editing ? 'Save' : 'Create'" :loading="saving" />
        </div>
      </form>
    </Dialog>
  </div>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 1rem;
}
.head h1 {
  margin: 0;
  font-size: 1.5rem;
}
.role-name {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-weight: 500;
}
.muted {
  color: var(--p-text-muted-color);
  display: block;
}
.field-error {
  color: var(--p-red-500);
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.form > label {
  font-weight: 500;
  margin-top: 0.5rem;
}
.group {
  border: 1px solid var(--p-content-border-color);
  border-radius: var(--p-content-border-radius);
  padding: 0.5rem 1rem;
}
.group legend {
  text-transform: capitalize;
  font-weight: 600;
  padding: 0 0.25rem;
}
.permission {
  display: flex;
  align-items: flex-start;
  gap: 0.5rem;
  padding: 0.25rem 0;
}
.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 1rem;
}
</style>
