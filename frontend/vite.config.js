import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// /api is proxied to the backend so the browser only ever talks to one origin
const proxy = { '/api': process.env.API_PROXY_TARGET || 'http://localhost:5000' }

// https://vite.dev/config/
export default defineConfig({
  plugins: [react()],
  server: { proxy },
  preview: { proxy },
})
