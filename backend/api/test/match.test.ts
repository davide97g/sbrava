import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/app.ts';
import { prepareShape, summarize, surfaceKind } from '../src/match.ts';
import { decode, encode } from '../src/polyline.ts';

test('polyline6 round trip', () => {
  const pts: [number, number][] = [[45.4722, 9.1785], [45.47301, 9.17912], [45.4741, 9.18]];
  const back = decode(encode(pts, 6), 6);
  for (const [i, p] of pts.entries()) {
    assert.ok(Math.abs(p[0] - back[i]![0]) < 1e-6 && Math.abs(p[1] - back[i]![1]) < 1e-6);
  }
});

test('prepareShape drops duplicates, keeps endpoints, caps size', () => {
  const pts = Array.from({ length: 20_000 }, (_, i) => [45 + i * 0.00005, 9, 1_800_000_000 + i] as [number, number, number]);
  pts.splice(1, 0, [45, 9, 1_800_000_000]); // duplicate of first
  const s = prepareShape(pts);
  assert.ok(s.length <= 4_000);
  assert.equal(s[0]!.lat, 45);
  assert.equal(s.at(-1)!.lat, pts.at(-1)![0]);
  assert.equal(s[0]!.time, 1_800_000_000);
});

test('surface buckets', () => {
  assert.equal(surfaceKind('paved_smooth', 'road'), 'asfalto');
  assert.equal(surfaceKind('gravel', 'road'), 'sterrato');
  assert.equal(surfaceKind('dirt', 'track'), 'sterrato');
  assert.equal(surfaceKind(undefined, 'path'), 'sentiero');
  assert.equal(surfaceKind('compacted', 'mountain_bike'), 'sentiero');
});

test('summarize aggregates edges and matched ratio', () => {
  const r = summarize(
    {
      shape: encode([[45, 9], [45.0045, 9]], 6), // ~500 m
      edges: [
        { length: 0.4, surface: 'paved', use: 'road' },
        { length: 0.1, surface: 'gravel', use: 'cycleway' },
      ],
      matched_points: [{ type: 'matched' }, { type: 'unmatched' }],
    },
    2,
  );
  assert.ok(Math.abs(r.distance - 500) <= 1);
  assert.deepEqual(r.surfaces.map((x) => x.kind), ['asfalto', 'sterrato']);
  assert.ok(Math.abs(r.surfaces[0]!.meters - 400) <= 1);
  assert.equal(r.ways[1]!.kind, 'ciclabile');
  assert.equal(r.matchedRatio, 0.5);
});

const fakeValhalla: typeof fetch = async (url, init) => {
  const u = String(url);
  if (u.endsWith('/status')) return new Response('{}');
  const body = JSON.parse(String(init?.body));
  assert.equal(body.costing, 'pedestrian');
  assert.equal(body.shape_match, 'map_snap');
  return Response.json({ shape: encode([[45, 9], [45.002, 9]], 6), edges: [{ length: 0.22, surface: 'dirt', use: 'path' }], matched_points: body.shape.map(() => ({ type: 'matched' })) });
};

test('POST /v1/match requires the token and returns a summary', async () => {
  const app = createApp({ valhallaUrl: 'http://v', appToken: 'secret', rateLimitPerMinute: 100, fetchImpl: fakeValhalla });
  const payload = JSON.stringify({ sport: 'run', points: [[45, 9, 1], [45.002, 9, 60]] });
  const denied = await app.request('/v1/match', { method: 'POST', body: payload, headers: { 'content-type': 'application/json' } });
  assert.equal(denied.status, 401);
  const ok = await app.request('/v1/match', { method: 'POST', body: payload, headers: { 'content-type': 'application/json', authorization: 'Bearer secret' } });
  assert.equal(ok.status, 200);
  const json = (await ok.json()) as { distance: number; surfaces: { kind: string }[]; matchedRatio: number };
  assert.ok(Math.abs(json.distance - 222) <= 2);
  assert.equal(json.surfaces[0]!.kind, 'sentiero');
  assert.equal(json.matchedRatio, 1);
});

test('POST /v1/match rejects malformed input', async () => {
  const app = createApp({ valhallaUrl: 'http://v', appToken: '', rateLimitPerMinute: 100, fetchImpl: fakeValhalla });
  const r = await app.request('/v1/match', { method: 'POST', body: '{"sport":"swim","points":[]}', headers: { 'content-type': 'application/json' } });
  assert.equal(r.status, 400);
});

test('rate limit answers 429', async () => {
  const app = createApp({ valhallaUrl: 'http://v', appToken: '', rateLimitPerMinute: 2, fetchImpl: fakeValhalla });
  const call = () => app.request('/v1/match', { method: 'POST', body: '{}', headers: { 'content-type': 'application/json' } });
  await call();
  await call();
  assert.equal((await call()).status, 429);
});
