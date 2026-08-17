# Nutri Agent MVP

A local-first nutrition tracker inspired by OpenNutriTracker, with a constrained
agent for planning and analysis.

## What is implemented

- Pantry-aware daily meal-plan drafts.
- Deterministic nutrition arithmetic and plan-vs-actual reconciliation.
- Evening review with planned, completed, substituted, and extra items.
- Agent chat with proposed (never automatic) long-term memory updates.
- Nutrition-label image parsing through a vision-capable model.
- Flutter mobile client skeleton with encrypted/local-storage-ready boundaries.
- Node.js API powered by `@earendil-works/pi-agent-core` and `pi-ai`.

The mobile app owns the source of truth. The API is stateless: each request carries
only the profile, pantry, plan, and intake context required for that operation.

## Repository layout

```text
apps/api       Node.js + TypeScript agent API
apps/mobile    Flutter client
contracts      HTTP contract and example payloads
```

## Run the API

Requirements: Node.js 22.19 or newer.

```powershell
Copy-Item .env.example .env
npm install
npm run dev
```

Without an API key, set `AGENT_DISABLED=true`. Planning and review still work via
the deterministic fallback, which is also what the tests exercise.

Health check:

```powershell
Invoke-RestMethod http://localhost:8787/health
```

## Run the Flutter app

Requirements: Flutter 3.32+ and Dart 3.8+.

```powershell
cd apps/mobile
flutter pub get
flutter run --dart-define=AGENT_API_URL=http://10.0.2.2:8787
```

Android Emulator uses `10.0.2.2` for the host machine. For iOS Simulator use
`http://127.0.0.1:8787`; for a physical device use the host LAN address.

## Safety boundaries

- The Pi coding-agent package is not used. Only the minimal agent and model SDKs
  are installed.
- The agent has no shell, filesystem, browser, network, or database tool.
- Nutrition totals are recalculated by application code after every agent draft.
- Writes and memory changes are returned as proposals for explicit confirmation.
- This is not a medical device and must not provide diagnosis or treatment advice.

## License note

This scaffold is newly written and does not copy OpenNutriTracker source. If you
later copy or modify OpenNutriTracker's GPLv3 code, the distributed derivative app
must comply with GPLv3. Pi's SDK packages are MIT licensed.
