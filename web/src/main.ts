import './assets/main.css'
import 'primeicons/primeicons.css'

import { createApp } from 'vue'
import { createPinia } from 'pinia'
import PrimeVue from 'primevue/config'
import ToastService from 'primevue/toastservice'
import ConfirmationService from 'primevue/confirmationservice'
import Aura from '@primeuix/themes/aura'

import App from './App.vue'
import router from './router'
import { connectSession, useAuthStore } from './stores/auth'

const app = createApp(App)

app.use(createPinia())

// Before the router, so the first navigation's /auth/me already sends the token.
connectSession(useAuthStore(), () => {
  const here = router.currentRoute.value
  if (!here.meta.public) {
    router.replace({ name: 'login', query: { redirect: here.fullPath } })
  }
})

app.use(router)
app.use(PrimeVue, {
  theme: {
    preset: Aura,
    options: { darkModeSelector: '.app-dark' },
  },
})
app.use(ToastService)
app.use(ConfirmationService)

app.mount('#app')
