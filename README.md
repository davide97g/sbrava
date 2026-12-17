# sbrava

Strava-like iOS app: precise GPS tracking with hands-free start, cartoon-styled OpenStreetMap maps, and a self-hosted backend.

- `ios/` SwiftUI app (iOS 18+). Generate the project with `xcodegen generate` in `ios/`. Copy `ios/Config/Secrets.example.xcconfig` to `ios/Config/Secrets.xcconfig` and set the API token.
- `backend/` Node 24 + Hono API with Valhalla map matching on OSM data. `backend/compose.yml` is the Dokploy stack; `backend/compose.local.yml` runs a small Turin extract locally.
- `map-styles/` MapLibre style JSONs (Toon Night, Ghibli Day, Pixel Quest, Neon Arcade) on OpenFreeMap tiles.
- `ROADMAP.md` features in priority order.

Map data © OpenStreetMap contributors.
