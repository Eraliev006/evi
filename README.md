<p align="center">
  <img src="docs/assets/evi-icon.png" width="88" alt="Evi mark">
</p>
<h1 align="center">Evi</h1>
<p align="center">A personal AI assistant for iPhone and Mac, backed by local models.</p>
<p align="center">SwiftUI · TypeScript · NestJS · PostgreSQL · Ollama</p>

<p align="center">
  <img src="docs/assets/evi-motion.gif" width="800" alt="Evi Balance mark in motion">
</p>

Evi combines a native chat interface with a small agent backend. Messages are stored in PostgreSQL; model inference runs through Ollama. The repository also contains a separate Auth service under development.

## What works today

- Native SwiftUI client for iPhone and Mac, including a quick-chat panel on macOS.
- Chat creation and message persistence, with ownership checks against a temporary development user.
- Idempotent message submission: retries reuse the original key and payload. Completed requests replay the saved result.
- Model discovery and selection through Ollama.
- Auth email-code requests through Gmail SMTP, with a 60-second resend cooldown.
- Internal OTP verification with five failed attempts, single-use codes, and version checks for concurrent resend.
- User and session repositories in a separate Auth database.

**Authentication is not integrated end to end.** The chat server still uses a fixed development user. OTP verification does not yet issue a session, and the Swift Auth client only supports requesting a code. Run this version locally; it is not ready for public deployment.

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

Set local database passwords consistently in the three files. Set `WORKSPACE_PATH` in `apps/server/.env` to an existing, dedicated directory: the agent can read files there. Never point it at a directory containing credentials or private documents.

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

Open `apps/ios/Evi.xcodeproj` in Xcode and select the Evi scheme. Choose your signing team for a device build. The project uses Xcode's `project.xcproj` format. On a physical iPhone, configure the chat server address in Settings using your Mac's LAN address rather than `localhost`.

## Checks

```bash
pnpm -r typecheck
scripts/test-swift.sh
```

The Swift script runs the test suite in a temporary Swift package because the Xcode scheme currently has no Test action. It requires macOS 26.6 and Swift 6.2 or later. It does not change the application project.

For an unsigned macOS build:

```bash
xcodebuild -project apps/ios/Evi.xcodeproj -scheme Evi \
  -configuration Debug -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO build
```

[Development status and API boundaries](docs/status.md)

## Next

Complete the OTP → user → session transaction, issue session tokens to web and native clients, and replace the chat server's development identity with Auth session validation. Linux deployment and CI follow that integration.

## Visuals

The Balance mark and accompanying motion were created for Evi in Ev Studio. The GIF is a silent excerpt from the v3 motion study, not a recording of the current authentication flow. See [asset provenance](docs/assets/README.md).
