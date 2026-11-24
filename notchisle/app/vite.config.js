import { resolve } from 'node:path'
import { defineConfig } from 'vite'
import tailwindcss from '@tailwindcss/vite'

// 多页应用：index / faq / privacy 三个入口
export default defineConfig({
  base: './',
  plugins: [tailwindcss()],
  server: {
    // 本地联调：pnpm api 起 5174，前端 /api 走代理，免 CORS
    proxy: {
      '/api': {
        target: 'http://127.0.0.1:5174',
        changeOrigin: true,
      },
    },
  },
  build: {
    outDir: 'dist',
    rollupOptions: {
      input: {
        index: resolve(__dirname, 'index.html'),
        faq: resolve(__dirname, 'faq.html'),
        privacy: resolve(__dirname, 'privacy.html'),
        portal: resolve(__dirname, 'portal.html'),
        subscribe: resolve(__dirname, 'subscribe.html'),
        success: resolve(__dirname, 'success.html'),
      },
    },
  },
})
