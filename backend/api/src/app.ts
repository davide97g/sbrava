import { Hono } from 'hono';
import { bodyLimit } from 'hono/body-limit';
import { bearerAuth } from 'hono/bearer-auth';
import { logger } from 'hono/logger';
import { MatchRequest, ValhallaError, matchTrack } from './match.ts';

export interface Config {
  valhallaUrl: string;
  /** Shared app token until accounts exist. Empty = auth disabled (dev only). */
  appToken: string;
  rateLimitPerMinute: number;
  fetchImpl?: typeof fetch;
}

export function createApp(cfg: Config) {
  const app = new Hono();
  app.use(logger());

  app.get('/health', (c) => c.json({ ok: true }));

  // Valhalla readiness: tiles take a while to build on first boot.
  app.get('/health/valhalla', async (c) => {
    try {
      const r = await (cfg.fetchImpl ?? fetch)(`${cfg.valhallaUrl}/status`, { signal: AbortSignal.timeout(3000) });
      return c.json({ ok: r.ok }, r.ok ? 200 : 503);
    } catch {
      return c.json({ ok: false }, 503);
    }
  });

  const v1 = new Hono();
  if (cfg.appToken) v1.use(bearerAuth({ token: cfg.appToken }));

  // Tiny fixed-window limiter per client IP (Cloudflare sets cf-connecting-ip).
  const hits = new Map<string, { window: number; count: number }>();
  v1.use(async (c, next) => {
    const ip = c.req.header('cf-connecting-ip') ?? c.req.header('x-forwarded-for')?.split(',')[0]?.trim() ?? 'local';
    const window = Math.floor(Date.now() / 60_000);
    const h = hits.get(ip);
    if (!h || h.window !== window) hits.set(ip, { window, count: 1 });
    else if (++h.count > cfg.rateLimitPerMinute) return c.json({ error: 'rate_limited' }, 429);
    if (hits.size > 10_000) hits.clear();
    await next();
  });

  v1.post('/match', bodyLimit({ maxSize: 4 * 1024 * 1024 }), async (c) => {
    const parsed = MatchRequest.safeParse(await c.req.json().catch(() => null));
    if (!parsed.success) return c.json({ error: 'invalid_request', issues: parsed.error.issues.slice(0, 5) }, 400);
    try {
      return c.json(await matchTrack(cfg.valhallaUrl, parsed.data, cfg.fetchImpl));
    } catch (e) {
      if (e instanceof ValhallaError) return c.json({ error: 'match_failed', detail: e.message }, e.status as 422 | 502);
      return c.json({ error: 'upstream_unavailable' }, 502);
    }
  });

  app.route('/v1', v1);
  app.notFound((c) => c.json({ error: 'not_found' }, 404));
  return app;
}
