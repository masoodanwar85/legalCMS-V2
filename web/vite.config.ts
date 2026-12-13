import { fileURLToPath, URL } from 'node:url'

import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import vueDevTools from 'vite-plugin-vue-devtools'

// The ColdBox server (box server start) listens on 8600, not 8500, which is
// the default port of a standalone Adobe ColdFusion install. In development Vite
// proxies /api to it, so the browser sees one origin and no CORS rules are
// needed. In production the built app is served from the same host as the API.
const apiTarget = process.env.LEGALCMS_API_URL ?? 'http://127.0.0.1:8600'

// https://vite.dev/config/
export default defineConfig({
  plugins: [vue(), vueDevTools()],
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url)),
    },
  },
  server: {
    // Each firm is its own host (demo.localhost:5173), and the proxy passes
    // that Host on so the API resolves the firm. Vite refuses hosts it does
    // not know, so allow every *.localhost.
    allowedHosts: ['.localhost'],
    proxy: {
      '/api': { target: apiTarget, changeOrigin: false },
    },
  },
})
