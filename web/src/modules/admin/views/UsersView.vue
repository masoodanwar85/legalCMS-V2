<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import DataTable, { type DataTablePageEvent } from 'primevue/datatable'
import Column from 'primevue/column'
import Button from 'primevue/button'
import Dialog from 'primevue/dialog'
import InputText from 'primevue/inputtext'
import Password from 'primevue/password'
import MultiSelect from 'primevue/multiselect'
import SelectButton from 'primevue/selectbutton'
import Tag from 'primevue/tag'
import Message from 'primevue/message'
import { useToast } from 'primevue/usetoast'
import type { User } from '@/api/types'
import { useAuthStore } from '@/stores/auth'
import { useConfirm } from 'primevue/useconfirm'
import {
  createUser,
  listRoles,
  listUsers,
  resetTwoStep,
  updateUser,
  type Role,
  type UserInput,
} from '../api'
import { fieldErrorsOf, isStale, messageOf } from '../errors'

const auth = useAuthStore()
const toast = useToast()
const confirm = useConfirm()

/** For someone who has lost both their phone and their recovery codes. */
function confirmResetTwoStep(user: User) {
  confirm.require({
    header: 'Reset two-step sign-in',
    message: `Turn off two-step sign-in for ${user.name}? They can sign in with their password alone until they set it up again.`,
    acceptLabel: 'Reset',
    rejectLabel: 'Cancel',
    accept: async () => {
      try {
        await resetTwoStep(user.id)
        toast.add({ severity: 'success', summary: 'Two-step sign-in reset', life: 3000 })
        await load()
      } catch (e) {
        toast.add({ severity: 'error', summary: 'Not reset', detail: messageOf(e), life: 6000 })
      }
    },
  })
}

const users = ref<User[]>([])
const roles = ref<Role[]>([])
const total = ref(0)
const page = ref(1)
const perPage = ref(25)
const loading = ref(false)
const failure = ref<string | null>(null)

const canCreate = computed(() => auth.can('users.create'))
const canUpdate = computed(() => auth.can('users.update'))

async function load() {
  loading.value = true
  failure.value = null
  try {
    const result = await listUsers(page.value, perPage.value)
    users.value = result.items
    total.value = result.meta.total
  } catch (e) {
    failure.value = messageOf(e)
  } finally {
    loading.value = false
  }
}

function onPage(event: DataTablePageEvent) {
  page.value = event.page + 1
  perPage.value = event.rows
  load()
}

onMounted(async () => {
  await load()
  if (auth.can('roles.view')) {
    try {
      roles.value = await listRoles()
    } catch {
      // Without the role list the dialog simply offers no roles to pick.
    }
  }
})

// ---- the create / edit dialog -------------------------------------------

const dialogOpen = ref(false)
const editing = ref<User | null>(null)
const saving = ref(false)
const formError = ref<string | null>(null)
const fieldErrors = ref<Record<string, string>>({})
/** The banner only when no message has a field of its own to sit beside. */
const showFormError = computed(() => !!formError.value && !Object.keys(fieldErrors.value).length)
const form = reactive<UserInput>({
  name: '',
  email: '',
  status: 'active',
  password: '',
  roleIds: [],
})
const statusOptions = [
  { label: 'Active', value: 'active' },
  { label: 'Inactive', value: 'inactive' },
]

function openCreate() {
  editing.value = null
  Object.assign(form, { name: '', email: '', status: 'active', password: '', roleIds: [] })
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

function openEdit(user: User) {
  editing.value = user
  Object.assign(form, {
    name: user.name,
    email: user.email,
    status: user.status,
    password: '',
    roleIds: (user.roles ?? []).map((r) => r.id),
  })
  formError.value = null
  fieldErrors.value = {}
  dialogOpen.value = true
}

const isSelf = computed(() => editing.value?.id === auth.user?.id)

async function save() {
  saving.value = true
  formError.value = null
  fieldErrors.value = {}
  try {
    if (editing.value) {
      // The version it was opened at, so a save made in the meantime by
      // someone else is refused instead of silently overwritten.
      await updateUser(editing.value.id, { ...form, version: editing.value.version })
      toast.add({ severity: 'success', summary: 'User updated', detail: form.name, life: 3000 })
    } else {
      await createUser({ ...form })
      toast.add({ severity: 'success', summary: 'User created', detail: form.name, life: 3000 })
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
</script>

<template>
  <div class="page">
    <header class="head">
      <h1>Users</h1>
      <Button v-if="canCreate" label="New user" icon="pi pi-plus" @click="openCreate" />
    </header>

    <Message v-if="failure" severity="error">{{ failure }}</Message>

    <DataTable
      :value="users"
      :loading="loading"
      lazy
      paginator
      :rows="perPage"
      :total-records="total"
      :rows-per-page-options="[10, 25, 50]"
      data-key="id"
      @page="onPage"
    >
      <Column field="name" header="Name" />
      <Column field="email" header="Email" />
      <Column header="Roles">
        <template #body="{ data }">
          <span class="tags">
            <Tag
              v-for="role in (data as User).roles"
              :key="role.id"
              :value="role.name"
              severity="secondary"
            />
          </span>
        </template>
      </Column>
      <Column header="Two-step">
        <template #body="{ data }">
          <Tag
            :value="(data as User).twoStepEnabled ? 'On' : 'Off'"
            :severity="(data as User).twoStepEnabled ? 'success' : 'secondary'"
          />
        </template>
      </Column>
      <Column header="Status">
        <template #body="{ data }">
          <Tag
            :value="(data as User).status"
            :severity="(data as User).status === 'active' ? 'success' : 'warn'"
          />
        </template>
      </Column>
      <Column v-if="canUpdate" header="" class="actions">
        <template #body="{ data }">
          <Button
            icon="pi pi-pencil"
            text
            rounded
            :aria-label="`Edit ${(data as User).name}`"
            @click="openEdit(data as User)"
          />
          <Button
            v-if="(data as User).twoStepEnabled"
            icon="pi pi-shield"
            text
            rounded
            severity="warn"
            :aria-label="`Reset two-step sign-in for ${(data as User).name}`"
            @click="confirmResetTwoStep(data as User)"
          />
        </template>
      </Column>
      <template #empty>No users yet.</template>
    </DataTable>

    <Dialog
      v-model:visible="dialogOpen"
      modal
      :header="editing ? 'Edit user' : 'New user'"
      class="form-dialog"
    >
      <form class="form" @submit.prevent="save">
        <Message v-if="showFormError" severity="error">{{ formError }}</Message>

        <label for="u-name">Name</label>
        <InputText id="u-name" v-model="form.name" :invalid="!!fieldErrors.name" required />
        <small v-if="fieldErrors.name" class="field-error">{{ fieldErrors.name }}</small>

        <label for="u-email">Email</label>
        <InputText
          id="u-email"
          v-model="form.email"
          type="email"
          :invalid="!!fieldErrors.email"
          required
        />
        <small v-if="fieldErrors.email" class="field-error">{{ fieldErrors.email }}</small>

        <label for="u-password">{{ editing ? 'New password (optional)' : 'Password' }}</label>
        <Password
          v-model="form.password"
          input-id="u-password"
          :feedback="false"
          toggle-mask
          autocomplete="new-password"
          :required="!editing"
          :invalid="!!fieldErrors.password"
          fluid
        />
        <small v-if="fieldErrors.password" class="field-error">{{ fieldErrors.password }}</small>

        <label for="u-roles">Roles</label>
        <MultiSelect
          v-model="form.roleIds"
          input-id="u-roles"
          :options="roles"
          option-label="name"
          option-value="id"
          placeholder="No roles"
          display="chip"
          :invalid="!!fieldErrors.roleIds"
          fluid
        />
        <small v-if="fieldErrors.roleIds" class="field-error">{{ fieldErrors.roleIds }}</small>

        <template v-if="editing">
          <label>Status</label>
          <SelectButton
            v-model="form.status"
            :options="statusOptions"
            option-label="label"
            option-value="value"
            :allow-empty="false"
            :disabled="isSelf"
          />
          <small v-if="isSelf" class="hint">You cannot deactivate your own account.</small>
          <small v-else-if="fieldErrors.status" class="field-error">{{ fieldErrors.status }}</small>
        </template>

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
.tags {
  display: inline-flex;
  flex-wrap: wrap;
  gap: 0.25rem;
}
.form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}
.form label {
  font-weight: 500;
  margin-top: 0.5rem;
}
.hint {
  color: var(--p-text-muted-color);
}
.field-error {
  color: var(--p-red-500);
}
.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 1rem;
}
</style>
