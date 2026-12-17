import { serve } from '@hono/node-server';
import { createApp } from './app.ts';

const port = Number(process.env.PORT ?? 8787);
const appToken = process.env.APP_TOKEN ?? '';
if (!appToken && process.env.NODE_ENV === 'production') {
  console.error('APP_TOKEN is required in production');
  process.exit(1);
}

const app = createApp({
  valhallaUrl: process.env.VALHALLA_URL ?? 'http://127.0.0.1:8002',
  appToken,
  rateLimitPerMinute: Number(process.env.RATE_LIMIT_PER_MINUTE ?? 60),
});

const server = serve({ fetch: app.fetch, port, hostname: '0.0.0.0' }, (i) => console.log(`sbrava-api on :${i.port}`));
for (const sig of ['SIGINT', 'SIGTERM'] as const) process.on(sig, () => server.close(() => process.exit(0)));
