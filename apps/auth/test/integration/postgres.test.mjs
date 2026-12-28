import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { NestFactory } from "@nestjs/core";
import { sql } from "drizzle-orm";

assert.equal(new URL(process.env.TEST_DATABASE_URL).pathname, "/evi_auth_test");
Object.assign(process.env, {
    DATABASE_URL: process.env.TEST_DATABASE_URL, SMTP_HOST: "smtp.invalid", SMTP_PORT: "465",
    SMTP_USER: "test", SMTP_PASSWORD: "test", SMTP_FROM: "fixture@example.org",
});
const { AppModule } = await import("../../src/app.module.ts");
const { DbService } = await import("../../src/db/db.service.ts");
const { EmailService } = await import("../../src/modules/email/email.service.ts");
const { EmailCodeRepository } = await import("../../src/modules/auth/email-code.repository.ts");
const { SessionRepository } = await import("../../src/modules/auth/session.repository.ts");

test("OTP and session lifecycle on PostgreSQL", async t => {
    const app = await NestFactory.create(AppModule, { logger: false, abortOnError: false });
    t.after(() => app.close());
    const db = app.get(DbService).getDb();
    const inbox = new Map();
    t.mock.method(app.get(EmailService), "sendLoginCode", async (address, code) => inbox.set(address, code));
    await app.listen(0, "127.0.0.1");
    const base = (await app.getUrl()) + "/auth/";
    function request(route, data, token) {
        return fetch(base + route, {
            method: route === "session" ? "GET" : "POST",
            headers: { "content-type": "application/json", ...(token && { authorization: "Bearer " + token }) },
            body: JSON.stringify(data),
        });
    }
    async function issue() {
        const email = randomUUID() + "@example.org";
        assert.equal((await request("request-code", { email })).status, 202);
        assert.match(inbox.get(email), /^\d{6}$/);
        return { email, code: inbox.get(email) };
    }
    async function login() {
        const response = await request("verify-code", await issue());
        assert.equal(response.status, 200);
        return response.json();
    }

    await t.test("one of two simultaneous verifications succeeds", async () => {
        const otp = await issue();
        assert.equal((await request("request-code", { email: otp.email })).status, 429);
        const results = await Promise.all([request("verify-code", otp), request("verify-code", otp)]);
        assert.deepEqual(results.map(r => r.status).sort(), [200, 401]);
        const { sessionToken, user } = await results.find(r => r.ok).json();
        const session = await request("session", undefined, sessionToken);
        assert.equal(session.status, 200);
        assert.equal((await session.json()).userId, user.id);
        assert.equal((await request("logout", undefined, sessionToken)).status, 204);
        assert.equal((await request("session", undefined, sessionToken)).status, 401);
    });

    await t.test("session insert failure rolls back user and code consumption", async () => {
        const otp = await issue();
        const failed = t.mock.method(app.get(SessionRepository), "create", async () => {
            throw new Error("fixture insert failure");
        });
        try {
            assert.equal((await request("verify-code", otp)).status, 500);
        } finally {
            failed.mock.restore();
        }
        const users = await db.execute(sql`SELECT id FROM users WHERE email = ${otp.email}`);
        assert.equal(users.rows.length, 0);
        assert.equal((await request("verify-code", otp)).status, 200);
    });

    await t.test("expired code and replaced version cannot be consumed", async () => {
        const otp = await issue();
        await db.execute(sql`UPDATE email_codes SET expires_at = now(), last_sent_at = now() - interval '2 minutes'
                             WHERE email = ${otp.email}`);
        assert.equal((await request("verify-code", otp)).status, 401);
        assert.equal((await request("request-code", { email: otp.email })).status, 202);
        const { rows } = await db.execute(sql`SELECT version FROM email_codes WHERE email = ${otp.email}`);
        assert.equal(rows[0].version, 2);
        const codes = app.get(EmailCodeRepository);
        const current = await codes.findByEmail(otp.email);
        assert.equal(await db.transaction(tx => codes.tryConsume(current.id, 1, tx)), undefined);
        assert.equal((await request("verify-code", { email: otp.email, code: inbox.get(otp.email) })).status, 200);
    });

    await t.test("idle and absolute expiry are enforced separately", async () => {
        const idle = await login();
        const expired = await login();
        await db.execute(sql`UPDATE sessions SET last_activity_at = now() - interval '8 days' WHERE user_id = ${idle.user.id}`);
        await db.execute(sql`UPDATE sessions SET expires_at = now() WHERE user_id = ${expired.user.id}`);
        for (const { sessionToken } of [idle, expired]) {
            assert.equal((await request("session", undefined, sessionToken)).status, 401);
        }
    });
});
