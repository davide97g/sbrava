# sbrava backend

Node 24 + Hono API in front of [Valhalla](https://github.com/valhalla/valhalla) for OSM map matching.

| | |
|---|---|
| Public URL | `https://sbrava-api.davideghiotto.it` (Cloudflare tunnel, TLS at the edge) |
| Dokploy | project `sbrava`, compose app `sbrava-curxld` (composeId `tuaJcoMWqi-eSq4AXZQfl`), compose path `./backend/compose.yml`, auto-deploy off |
| Secrets | `APP_TOKEN` in the Dokploy app env; the same value goes in `ios/Config/Secrets.xcconfig` (both gitignored locally in `backend/.env`) |
| Data | volume `sbrava-valhalla`: Italy extract + routing tiles, built on first boot (~1 h), reused after |

## Endpoints

- `GET /health` API up
- `GET /health/valhalla` 200 once routing tiles are loaded, 503 while building
- `POST /v1/match` (Bearer `APP_TOKEN`)
  ```json
  { "sport": "run", "points": [[45.47, 9.18, 1800000000], ...], "accuracy": 5 }
  ```
  returns `{ coordinates, distance, matchedRatio, surfaces: [{kind, meters}], ways: [{kind, meters}] }`.
  `kind` for surfaces: `asfalto | sterrato | sentiero | altro`. 422 when the track cannot be matched.
  Runs/walks/hikes use pedestrian costing with every SAC trail allowed; rides use bicycle (hybrid).

## Develop

```sh
cd api && npm install && npm test          # unit tests, no Valhalla needed
docker compose -f compose.local.yml up -d sbrava-valhalla   # Turin extract, ready in ~1 min
VALHALLA_URL=http://127.0.0.1:8002 APP_TOKEN=dev-token npm run dev
```

Node runs the TypeScript directly (type stripping), so there is no build step.

## Release

Push to `main`, then deploy (Dokploy auto-deploy is off, as everywhere on the homelab):

```sh
curl -X POST -H "x-api-key: $DOKPLOY_API_KEY" -H 'content-type: application/json' \
  "$DOKPLOY_URL/api/compose.deploy" --data '{"composeId":"tuaJcoMWqi-eSq4AXZQfl"}'
```

To refresh OSM data: set `force_rebuild=True` in the Valhalla env for one deploy, then back to `False`.
