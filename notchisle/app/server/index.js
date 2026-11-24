// server/index.js — API 入口（开发时与 Vite 并行：pnpm dev + pnpm api）
//
// 生产形态：静态站 dist/ 由 CDN 直出，API 独立容器跑本文件（PORT 默认 5174）。
// 本地一体化：dist 存在时同端口托管静态文件，方便 pnpm build && pnpm api 验收。

import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { serve } from '@hono/node-server';
import { serveStatic } from '@hono/node-server/serve-static';
import { app } from './app.js';

const port = Number(process.env.PORT || 5174);
const distDir = join(import.meta.dirname, '..', 'dist');

if (existsSync(join(distDir, 'index.html'))) {
  app.get('/', serveStatic({ root: distDir, path: 'index.html' }));
  app.use('/*', serveStatic({ root: distDir }));
  console.log(`[api] serving static dist from ${distDir}`);
}

serve({ fetch: app.fetch, port }, (info) => {
  console.log(`[api] 灵屿 NotchIsle API listening on http://127.0.0.1:${info.port}`);
});
