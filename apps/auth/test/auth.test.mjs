import assert from "node:assert/strict";
import { randomUUID, createHash } from "node:crypto";
import { test } from "node:test";
import { NestFactory } from "@nestjs/core";
import { VerifyCodeRequestSchema } from "@ev/contracts";
import * as argon2 from "argon2";

Object.assign(process.env, {
    DATABASE_URL: "postgres://localhost:1/test", SMTP_HOST: "smtp.invalid", SMTP_PORT: "465",
    SMTP_USER: "test", SMTP_PASSWORD: "test", SMTP_FROM: "fixture@example.org",
});
const { AppModule } = await import("../src/app.module.ts");
const { AuthService } = await import("../src/modules/auth/auth.service.ts");
const { SessionService } = await import("../src/modules/auth/session.service.ts");
const { setupOpenApi } = await import("../src/openapi.ts");
const email = "fixture@example.org";

test("Nest resolves Auth and generates OpenAPI", async t => {
    const app = await NestFactory.create(AppModule, { logger: false, abortOnError: false });
    t.after(() => app.close());
    setupOpenApi(app);
    await app.init();
    assert.ok(app.get(AuthService));
});

test("OTP preserves leading zeros and rejects malformed input", () => {
    for (const code of [123456, "12345", "0000000", "12345X", "123456\n"]) {
        assert.equal(VerifyCodeRequestSchema.safeParse({ email, code }).success, false);
    }
    assert.equal(VerifyCodeRequestSchema.parse({ email, code: "000123" }).code, "000123");
});

test("expired, used and exhausted codes never reach verification", async () => {
    for (const [record, status] of [
        [undefined, 401], [{ isUsed: true }, 401], [{ expiresAt: new Date(0) }, 401],
        [{ expiresAt: new Date(Date.now() + 60000), attempts: 5 }, 429],
    ]) {
        const service = new AuthService(null, { findByEmail: async () => record });
        await assert.rejects(service.verifyCode("123456", email), { status });
    }
});

test("fifth invalid attempt locks the current code version", async () => {
    const record = { id: randomUUID(), version: 7, expiresAt: new Date(Date.now() + 60000),
        attempts: 4, codeHash: await argon2.hash("123456") };
    const service = new AuthService(null, {
        findByEmail: async () => record,
        async tryIncrementAttempts(id, version) {
            assert.equal(id, record.id);
            assert.equal(version, 7);
            return { attempts: 5 };
        },
    });
    await assert.rejects(service.verifyCode("654321", email), { status: 429 });
});

test("login budget is shared across addresses", async () => {
    const service = new AuthService(null, { findByEmail: async () => undefined });
    for (let i = 0; i < 20; i++) {
        await assert.rejects(service.verifyCode("123456", i + email), { status: 401 });
    }
    await assert.rejects(service.requestCode(email), { status: 429 });
});

test("sessions use the token digest and reject revoked credentials", async () => {
    const row = { id: randomUUID(), userId: randomUUID() };
    const service = new SessionService({
        async findActiveAndUpdateActivity(hash) {
            return hash === createHash("sha256").update("valid").digest("hex") ? row : undefined;
        },
    });
    assert.deepEqual(await service.validateSession("valid"), { userId: row.userId, sessionId: row.id });
    await assert.rejects(service.validateSession("revoked"), { status: 401 });
});

test("HTTP rejects invalid codes and missing sessions before database access", async t => {
    const app = await NestFactory.create(AppModule, { logger: false, abortOnError: false });
    t.after(() => app.close());
    await app.listen(0, "127.0.0.1");
    const base = await app.getUrl();
    const session = await fetch(base + "/auth/session");
    assert.equal(session.status, 401);
    const result = await fetch(base + "/auth/verify-code", {
        method: "POST", headers: { "content-type": "application/json" },
        body: JSON.stringify({ email, code: "12" }),
    });
    assert.equal(result.status, 400);
});
