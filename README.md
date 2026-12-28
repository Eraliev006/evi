<p align="center">
  <img src="docs/assets/evi-icon.png" width="88" alt="Evi mark">
</p>
<h1 align="center">Evi</h1>
<p align="center">A personal AI assistant for iPhone and Mac, backed by local models.</p>
<p align="center">SwiftUI · TypeScript · NestJS · PostgreSQL · Ollama</p>

<p align="center">
  <img src="docs/assets/evi-motion.gif" width="800" alt="Evi Balance mark in motion">
</p>

Evi combines a native chat interface with a small agent backend. Messages are stored in PostgreSQL; model inference runs through Ollama. A separate Auth service handles email codes and sessions.

## What works today

- Native SwiftUI client for iPhone and Mac, including a quick-chat panel on macOS.
- Email-code sign-in, Keychain session storage, session restoration and logout.
- Chat creation, history and ownership checks using the signed-in user.
- Idempotent message submission with replay of completed or failed requests.
- Local Ollama model discovery and text chat. The API does not expose file tools.

Designed for a private deployment. See the [Linux runbook](docs/deployment.md) before installing.

## Repository

| Path | Purpose |
| --- | --- |
| `apps/ios` | SwiftUI application and Swift tests |
| `apps/server` | Chat API, agent loop, Ollama adapter, chat database |
| `apps/auth` | Email-code authentication and session persistence |
| `packages/contracts` | Shared Zod schemas and TypeScript types |
| `docs/assets` | Evi mark and motion from Ev Studio |

## Run locally

You need Node.js 26, pnpm 11.24.0, Docker Compose, and Ollama. The native app uses Xcode with the iOS 26 / macOS 26.6 SDKs.

```bash
pnpm install --frozen-lockfile
cp .env.example .env
cp apps/server/.env.example apps/server/.env
cp apps/auth/.env.example apps/auth/.env
```

Set local database passwords consistently in the three files. Configure SMTP in the Auth environment. The server uses AUTH_URL to validate Bearer sessions.

```bash
docker compose up -d
pnpm --filter @ev/server db:migrate
pnpm --filter @ev/auth db:migrate
ollama pull qwen3:8b
```

Start Ollama if it is not already running. Then start the services in separate terminals:

```bash
pnpm --filter @ev/server dev
pnpm --filter @ev/auth dev
```

The chat API listens on `8080`; Auth listens on `8081`. To start Auth, populate its SMTP settings with your sender account and app password. No real email is sent merely by starting the service. Never commit `.env` files.

Open `apps/ios/Evi.xcodeproj` in Xcode and select the Evi scheme. Choose your signing team for a device build. The project uses Xcode's `project.xcproj` format. On a physical iPhone, configure both service URLs in Settings. Use private HTTPS endpoints for real accounts.

## Checks

```bash
pnpm -r typecheck
pnpm -r test
bash scripts/test-swift.sh
```

The Swift script runs the test suite in a temporary Swift package because the Xcode scheme currently has no Test action. It requires macOS 26.6 and Swift 6.2 or later. It does not change the application project. The real Keychain check may be skipped when the host cannot reach Keychain. Set EVI_REQUIRE_KEYCHAIN=1 for release verification.

For an unsigned macOS build:

```bash
xcodebuild -project apps/ios/Evi.xcodeproj -scheme Evi \
  -configuration Debug -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

[Development status and API boundaries](docs/status.md)

## Delivery

GitHub Actions checks the TypeScript workspace, two PostgreSQL migration chains, HTTP integration tests, Swift tests and a deployment rehearsal. A successful manual run on main packages the verified revision for [installation on Linux](docs/deployment.md). No runner needs inbound access to the PC.

## Visuals

The Balance mark and accompanying motion were created for Evi in Ev Studio. The GIF is a silent excerpt from the v3 motion study, not a recording of the current authentication flow. See [asset provenance](docs/assets/README.md).
