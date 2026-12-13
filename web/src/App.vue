<script setup lang="ts">
import { RouterView, useRoute } from 'vue-router'
import Toast from 'primevue/toast'
import ConfirmDialog from 'primevue/confirmdialog'
import AppLayout from '@/layouts/AppLayout.vue'

const route = useRoute()
</script>

<template>
  <Toast />
  <ConfirmDialog />
  <RouterView v-if="route.meta.bare" />
  <AppLayout v-else>
    <RouterView />
  </AppLayout>
</template>
