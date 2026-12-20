<script setup lang="ts">
import { ref } from 'vue'
import { RouterLink } from 'vue-router'
import Button from 'primevue/button'
import Column from 'primevue/column'
import Tag from 'primevue/tag'
import { useToast } from 'primevue/usetoast'
import { useAuthStore } from '@/stores/auth'
import { labelOf } from '@/modules/billing/api'
import EstateRegister from '../components/EstateRegister.vue'
import FormDialog from '../components/FormDialog.vue'
import { editForm, releaseForm } from '../custody'
import { choicesOf, type FormSpec } from '../forms'
import { listCustody } from '../api'

/** Every original document the firm holds, or has held, for someone. */
const auth = useAuthStore()
const toast = useToast()
const register = ref<{ load: () => Promise<void> } | null>(null)
const form = ref<FormSpec | null>(null)

function stale() {
  toast.add({ severity: 'warn', summary: 'Someone else changed this. Try again.', life: 4000 })
  register.value?.load()
}
</script>

<template>
  <div>
    <EstateRegister
      ref="register"
      title="Safe custody"
      intro="Original documents the firm holds. To take one in, open the owner’s matter and use its Wills and estate card."
      search-for="Owner, document, packet, place or matter"
      :source="listCustody"
      :statuses="choicesOf(['held', 'released'])"
      start-status="held"
    >
      <Column header="Document">
        <template #body="{ data }">
          {{ data.description }}
          <div class="hint">{{ labelOf(data.kind) }}</div>
        </template>
      </Column>
      <Column field="ownerName" header="Whose it is" />
      <Column header="Where">
        <template #body="{ data }">
          {{ data.location }}
          <div v-if="data.packetReference" class="hint">{{ data.packetReference }}</div>
        </template>
      </Column>
      <Column header="Matter">
        <template #body="{ data }">
          <RouterLink :to="{ name: 'matter', params: { id: data.matterId } }">
            {{ data.matterNumber }}
          </RouterLink>
        </template>
      </Column>
      <Column header="Received">
        <template #body="{ data }">
          {{ data.receivedOn }}
          <div class="hint">from {{ data.receivedFrom }}</div>
        </template>
      </Column>
      <Column header="">
        <template #body="{ data }">
          <template v-if="data.status === 'released'">
            <Tag value="Released" severity="secondary" />
            <div class="hint">
              {{ data.releasedOn }} to {{ data.releasedTo }} by {{ data.releasedByName }}:
              {{ data.releaseAuthority }}
            </div>
          </template>
          <div v-else-if="auth.can('estates.manage')" class="row">
            <Button label="Change" size="small" text @click="form = editForm(data)" />
            <Button label="Release" size="small" text @click="form = releaseForm(data)" />
          </div>
        </template>
      </Column>
    </EstateRegister>
    <FormDialog v-model="form" @done="register?.load()" @stale="stale" />
  </div>
</template>

<style scoped>
.hint {
  color: var(--p-text-muted-color);
  font-size: 0.875rem;
}
.row {
  display: flex;
}
</style>
