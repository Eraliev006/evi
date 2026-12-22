# Development status

## Chat API

- `POST /c`: create a chat; optional title.
- `POST /c/:chatId/messages`: submit messages and optional model. Requires a UUID `Idempotency-Key` header.
- `GET /models`: available models and the default model.

Chat creation, listing (`GET /c`) and message submission require a Bearer session validated by Auth. Ownership uses the authenticated user ID. Existing development chat owner IDs have not been remapped. Listing has no pagination or guaranteed order; message-history restoration is not implemented.

Completed sends replay the saved reply. Processing or payload conflicts return 409. Failed sends replay their saved error; they are not automatically rerun. Abandoned processing requests require manual recovery. POST replay currently uses Nest's default 201 status.

## Auth API

Swagger UI is available at `http://localhost:8081/docs` when Auth is running. The OpenAPI document is at `/docs-json`. Request and response schemas are generated from the existing Zod DTOs. Swagger's **Try it out** executes real requests: requesting a code sends an email, and verifying a code consumes it and creates a session.

`POST /auth/request-code` accepts an email. Success is 202 with `message` and `retryAfter` in seconds. Invalid input is 400, cooldown is 429, and delivery failure is 503. A delivery failure retains the saved code record and cooldown.

Codes last five minutes; resend replaces the prior code after a 60-second cooldown. Internal verification enforces five failed attempts, single use, and a version check against concurrent resend. `POST /auth/verify-code` consumes the code and returns a session token.

Session storage supports 7 days of inactivity and a 30-day absolute lifetime. OTP consumption, user creation and session issuance share a transaction. `GET /auth/session` validates Bearer sessions; `POST /auth/logout` revokes the current session.

## Swift

The chat client preserves server chat identity and reuses an immutable payload and idempotency key for retry. A deliberate new generation uses a new key. Pending retries are in memory only; chat creation itself is not idempotent.

Swift clients provide email-code sign-in, Keychain session storage, restoration, logout and authenticated chat requests. Auth and Server addresses are independently configurable. Local HTTP defaults are for development.

## Testing limits

Repository and service checks have been run locally against PostgreSQL, including competing OTP updates and message deduplication. Those checks were temporary verification scripts, not a committed backend regression suite. Typecheck alone does not establish runtime correctness.

Do not expose this development version to the public internet. Request-wide abuse limits, deployment configuration and production hardening remain unfinished. `/models` is public and Auth Swagger is unconditional. See [DEPLOY-1](deploy-1.md).
