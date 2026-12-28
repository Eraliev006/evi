# Development status

## Chat API

- `POST /c`: create a chat; optional title.
- `POST /c/:chatId/messages`: submit messages and optional model. Requires a UUID `Idempotency-Key` header.
- `GET /models`: available models and the default model.

Chat creation, listing (`GET /c`) and message submission require a Bearer session validated by Auth. Ownership uses the authenticated user ID. Existing development chat owner IDs have not been remapped. Listing is ordered by recent activity and chat ID, without pagination. `GET /c/:chatId/messages` returns ordered persisted user/assistant messages after ownership validation.

Completed sends replay the saved reply. Processing or payload conflicts return 409. Failed sends replay their saved error; they are not automatically rerun. Retrying a processing request older than ten minutes marks it failed. No background job runs. POST replay currently uses Nest's default 201 status.

## Auth API

In development, Swagger UI is available at `http://localhost:8081/docs` when Auth is running. The OpenAPI document is at `/docs-json`. Request and response schemas are generated from the existing Zod DTOs. Swagger's **Try it out** executes real requests: requesting a code sends an email, and verifying a code consumes it and creates a session.

`POST /auth/request-code` accepts an email. Success is 202 with `message` and `retryAfter` in seconds. Invalid input is 400, cooldown is 429, and delivery failure is 503. A delivery failure retains the saved code record and cooldown.

Codes last five minutes; resend replaces the prior code after a 60-second cooldown. Internal verification enforces five failed attempts, single use, and a version check against concurrent resend. `POST /auth/verify-code` consumes the code and returns a session token.

Session storage supports 7 days of inactivity and a 30-day absolute lifetime. OTP consumption, user creation and session issuance share a transaction. `GET /auth/session` validates Bearer sessions; `POST /auth/logout` revokes the current session.

## Swift

The chat client preserves server chat identity and reuses an immutable payload and idempotency key for retry. A deliberate new generation uses a new key. Pending retries are in memory only; chat creation itself is not idempotent.

Swift clients provide email-code sign-in, Keychain session storage, restoration, logout and authenticated chat requests. Auth and Server addresses are independently configurable. Local HTTP defaults are for development. Saved chats load after sign-in/restoration and on foreground; selecting a saved chat lazily loads its messages. History failures offer retry and block sending incomplete context. The client does not expose deletion or editing of saved history. An already open chat is not continuously synchronized between devices.

## Limits and verification

- The private deployment permits two concurrent generations per process. Additional sends return 429. Each catalog request has a four-second timeout and each generation has a 150-second deadline. A model may have a null contextLength.
- Auth accepts up to 20 code request or verification attempts per process in a rolling minute, in addition to per-address and per-code checks. The in-memory budget resets on restart.
- GET /models needs private network access controls. Production disables Swagger and binds both APIs to loopback. Use the [deployment runbook](deployment.md).
- Run `pnpm -r test` for tests without external services. Integration tests require disposable PostgreSQL databases named evi_auth_test and evi_test. For each workspace, set DATABASE_URL and TEST_DATABASE_URL to the same disposable database, run db:migrate twice, then test:integration. See the CI workflow for exact commands. Never use live data. The suites insert fixture records and mock email and model delivery.
