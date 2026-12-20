# Development status

## Chat API

- `POST /c`: create a chat; optional title.
- `POST /c/:chatId/messages`: submit messages and optional model. Requires a UUID `Idempotency-Key` header.
- `GET /models`: available models and the default model.

Chat ownership currently uses a fixed development user ID. Moving the users table to Auth did not authenticate these endpoints. Existing chat owner IDs have not been remapped.

Completed sends replay the saved reply. Processing or payload conflicts return 409. Failed sends replay their saved error; they are not automatically rerun. Abandoned processing requests require manual recovery. POST replay currently uses Nest's default 201 status.

## Auth API

`POST /auth/request-code` accepts an email. Success is 202 with `message` and `retryAfter` in seconds. Invalid input is 400, cooldown is 429, and delivery failure is 503. A delivery failure retains the saved code record and cooldown.

Codes last five minutes; resend replaces the prior code after a 60-second cooldown. Internal verification enforces five failed attempts, single use, and a version check against concurrent resend. There is no public verification/login endpoint yet.

Session storage supports 7 days of inactivity and a 30-day absolute lifetime. Session issuance, token handling, and an authenticated internal verification API are not integrated. Repositories must still participate in one transaction for OTP consumption, user creation, and session creation.

## Swift

The chat client preserves server chat identity and reuses an immutable payload and idempotency key for retry. A deliberate new generation uses a new key. Pending retries are in memory only; chat creation itself is not idempotent.

`AuthClient` supports only requesting an email code from an independently supplied Auth base URL. No sign-in UI or session storage is enabled before the server contract is ready.

## Testing limits

Repository and service checks have been run locally against PostgreSQL, including competing OTP updates and message deduplication. Those checks were temporary verification scripts, not a committed backend regression suite. Typecheck alone does not establish runtime correctness.

Do not expose this development version to the public internet. Access control integration, request-wide abuse limits, deployment configuration, and the planned storage protection remain unfinished.
