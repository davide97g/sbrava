import { z } from 'zod';
import { decode, distance, type LatLon } from './polyline.ts';

export const Sport = z.enum(['run', 'walk', 'hike', 'ride']);
export type Sport = z.infer<typeof Sport>;

export const MatchRequest = z.object({
  sport: Sport,
  // [lat, lon, unixSeconds?]
  points: z
    .array(z.tuple([z.number().min(-90).max(90), z.number().min(-180).max(180)]).rest(z.number()))
    .min(2)
    .max(50_000),
  /** Median horizontal accuracy of the fixes (m). Tunes how far Valhalla may snap. */
  accuracy: z.number().min(1).max(100).optional(),
});
export type MatchRequest = z.infer<typeof MatchRequest>;

/** What the app shows: a clean line plus where it ran (asphalt, gravel, trail...). */
export interface MatchResult {
  coordinates: LatLon[];
  distance: number; // metres along the matched path
  matchedRatio: number; // share of input points Valhalla could snap, 0..1
  surfaces: { kind: SurfaceKind; meters: number }[];
  ways: { kind: WayKind; meters: number }[];
}

export type SurfaceKind = 'asfalto' | 'sterrato' | 'sentiero' | 'altro';
export type WayKind = 'strada' | 'ciclabile' | 'pedonale' | 'sentiero' | 'altro';

// Valhalla trace input limits (service_limits.trace.max_shape defaults to 16000);
// we stay far below and pick spacing so long rides keep shape.
const MAX_SHAPE = 4_000;

/** Drop near-duplicate fixes, then thin uniformly to MAX_SHAPE. */
export function prepareShape(points: MatchRequest['points']): { lat: number; lon: number; time?: number }[] {
  const minSpacing = 4; // metres
  const kept: MatchRequest['points'] = [];
  for (const p of points) {
    const last = kept.at(-1);
    if (!last || distance([last[0], last[1]], [p[0], p[1]]) >= minSpacing) kept.push(p);
  }
  if (kept.at(-1) !== points.at(-1)) kept.push(points.at(-1)!);
  const step = Math.max(1, Math.ceil((kept.length - 1) / (MAX_SHAPE - 1)));
  const thinned = kept.filter((_, i) => i % step === 0 || i === kept.length - 1);
  return thinned.map(([lat, lon, t]) => (t !== undefined ? { lat, lon, time: Math.round(t) } : { lat, lon }));
}

export function costingFor(sport: Sport): string {
  return sport === 'ride' ? 'bicycle' : 'pedestrian';
}

export function surfaceKind(surface: string | undefined, use: string | undefined): SurfaceKind {
  if (surface === 'path' || surface === 'impassable' || use === 'path' || use === 'mountain_bike' || use === 'bridleway' || use === 'steps') return 'sentiero';
  if (surface === 'paved_smooth' || surface === 'paved' || surface === 'paved_rough') return 'asfalto';
  if (surface === 'compacted' || surface === 'dirt' || surface === 'gravel' || use === 'track') return 'sterrato';
  return 'altro';
}

export function wayKind(use: string | undefined): WayKind {
  switch (use) {
    case 'cycleway':
      return 'ciclabile';
    case 'footway':
    case 'sidewalk':
    case 'pedestrian':
    case 'pedestrian_crossing':
    case 'living_street':
      return 'pedonale';
    case 'path':
    case 'track':
    case 'mountain_bike':
    case 'bridleway':
    case 'steps':
      return 'sentiero';
    case 'road':
    case 'service_road':
    case 'alley':
    case 'driveway':
    case 'parking_aisle':
    case 'culdesac':
      return 'strada';
    default:
      return 'altro';
  }
}

interface ValhallaEdge {
  length?: number; // km
  surface?: string;
  use?: string;
}
interface ValhallaTrace {
  shape?: string;
  edges?: ValhallaEdge[];
  matched_points?: { type?: string }[];
}

export function summarize(trace: ValhallaTrace, inputCount: number): MatchResult {
  const coordinates = trace.shape ? decode(trace.shape, 6) : [];
  // Distance from the matched geometry: edge.length can describe whole edges, not the part run.
  let shapeLength = 0;
  for (let i = 1; i < coordinates.length; i++) shapeLength += distance(coordinates[i - 1]!, coordinates[i]!);
  const surfaces = new Map<SurfaceKind, number>();
  const ways = new Map<WayKind, number>();
  let total = 0;
  for (const e of trace.edges ?? []) {
    const m = (e.length ?? 0) * 1000;
    total += m;
    const s = surfaceKind(e.surface, e.use);
    surfaces.set(s, (surfaces.get(s) ?? 0) + m);
    const w = wayKind(e.use);
    ways.set(w, (ways.get(w) ?? 0) + m);
  }
  const matched = (trace.matched_points ?? []).filter((p) => p.type === 'matched' || p.type === 'interpolated').length;
  // Edge totals give the mix; scale it onto the geometry's length.
  const scale = total > 0 && shapeLength > 0 ? shapeLength / total : 1;
  const toList = <K extends string>(map: Map<K, number>) =>
    [...map.entries()].map(([kind, meters]) => ({ kind, meters: Math.round(meters * scale) })).sort((a, b) => b.meters - a.meters);
  return {
    coordinates,
    distance: Math.round(shapeLength || total),
    matchedRatio: inputCount > 0 ? Math.min(1, matched / inputCount) : 0,
    surfaces: toList(surfaces),
    ways: toList(ways),
  };
}

export class ValhallaError extends Error {
  readonly status: number;
  constructor(message: string, status: number) {
    super(message);
    this.status = status;
  }
}

export async function matchTrack(valhallaUrl: string, req: MatchRequest, fetchImpl: typeof fetch = fetch): Promise<MatchResult> {
  const shape = prepareShape(req.points);
  const body = {
    shape,
    costing: costingFor(req.sport),
    // Default pedestrian costing refuses anything above sac_scale T1: allow real mountain trails.
    costing_options: {
      pedestrian: { max_hiking_difficulty: 6, walkway_factor: 0.9 },
      bicycle: { bicycle_type: 'Hybrid', use_roads: 0.5 },
    },
    shape_match: 'map_snap',
    // Without timestamps Valhalla only uses geometry; with them it also rejects impossible jumps.
    use_timestamps: shape.every((p) => p.time !== undefined),
    trace_options: {
      gps_accuracy: Math.min(25, Math.max(5, req.accuracy ?? 8)),
      search_radius: Math.min(75, Math.max(30, 3 * (req.accuracy ?? 8))),
      breakage_distance: 2000,
      turn_penalty_factor: 100,
    },
    filters: {
      attributes: ['shape', 'edge.length', 'edge.surface', 'edge.use', 'matched.type'],
      action: 'include',
    },
  };
  const res = await fetchImpl(`${valhallaUrl}/trace_attributes`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => '');
    // 400 from Valhalla = track it cannot match (no roads nearby); surface it, do not 500.
    throw new ValhallaError(text.slice(0, 300) || `valhalla ${res.status}`, res.status >= 500 ? 502 : 422);
  }
  return summarize((await res.json()) as ValhallaTrace, shape.length);
}
