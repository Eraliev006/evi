import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { NestFactory } from "@nestjs/core";
import { sql } from "drizzle-orm";
import { ChatMessagesResponseSchema, ResponseChatsSchema } from "@ev/contracts";

assert.equal(new URL(process.env.TEST_DATABASE_URL).pathname, "/evi_test");
Object.assign(process.env, {
    DATABASE_URL: process.env.TEST_DATABASE_URL, AUTH_URL: "http://auth.invalid",
    OLLAMA_URL: "http://ollama.invalid", OLLAMA_MODEL: "local",
});
const { AppModule } = await import("../../src/app.module.ts");
const { DbService } = await import("../../src/db/db.service.ts");

test("chat ownership and idempotency on PostgreSQL", async t => {
    const app = await NestFactory.create(AppModule, { logger: false, abortOnError: false });
    t.after(() => app.close());
    const db = app.get(DbService).getDb();
    await app.listen(0, "127.0.0.1");
    const base = await app.getUrl();
    const sendHttp = globalThis.fetch;
    const users = { "Bearer owner": randomUUID(), "Bearer other": randomUUID() };
    let generations = 0;
    let fail = false;
    t.mock.method(globalThis, "fetch", async (url, options) => {
        if (url === "http://auth.invalid/auth/session") {
            const userId = users[options.headers.Authorization];
            return userId ? Response.json({ userId, sessionId: randomUUID() }) : new Response(null, { status: 401 });
        }
        if (url === "http://ollama.invalid/api/tags") return Response.json({ models: [{ name: "local" }] });
        assert.equal(url, "http://ollama.invalid/api/chat");
        generations++;
        if (fail) throw new DOMException("timeout", "TimeoutError");
        return Response.json({ message: { role: "assistant", content: "reply", tool_calls: [] } });
    });
    function http(path, user = "owner", body, key) {
        return sendHttp(base + path, {
            method: body ? "POST" : "GET",
            headers: {
                "content-type": "application/json",
                ...(user && { authorization: "Bearer " + user }),
                ...(key && { "idempotency-key": key }),
            },
            body: JSON.stringify(body),
        });
    }
    const created = await http("/c", "owner", { title: "Example" });
    assert.equal(created.status, 201);
    const { id } = await created.json();
    const route = "/c/" + id + "/messages";
    const body = { messages: [{ role: "user", content: "hello" }] };
    const key = randomUUID();
    const send = () => http(route, "owner", body, key);

    await t.test("missing credentials, invalid key and foreign chat", async () => {
        assert.equal((await http("/c", null)).status, 401);
        assert.equal((await http(route, "owner", body)).status, 400);
        assert.equal((await http(route, "other")).status, 404);
        assert.equal((await http(route, "other", body, key)).status, 404);
        const list = ResponseChatsSchema.parse(await (await http("/c", "other")).json());
        assert.equal(list.chats.length, 0);
        assert.equal(generations, 0);
    });

    await t.test("concurrent sends, replay and conflict", async () => {
        const responses = await Promise.all([send(), send()]);
        assert.ok(responses.some(r => r.status === 201));
        assert.ok(responses.every(r => r.status === 201 || r.status === 409));
        const initial = await responses.find(r => r.ok).json();
        assert.deepEqual(await (await send()).json(), initial);
        assert.equal((await http(route, "owner", { ...body, model: "local" }, key)).status, 409);
        assert.equal(generations, 1);
        const history = ChatMessagesResponseSchema.parse(await (await http(route)).json());
        assert.deepEqual(history.messages.map(m => m.content), ["hello", "reply"]);
    });

    await t.test("a saved timeout is replayed without a new generation", async () => {
        fail = true;
        const failedKey = randomUUID();
        for (let i = 0; i < 2; i++) {
            const response = await http(route, "owner", body, failedKey);
            assert.equal(response.status, 503);
            assert.equal((await response.json()).code, "model_unavailable");
        }
        assert.equal(generations, 2);
    });

    await t.test("a stale processing record becomes terminal on retry", async () => {
        const stale = randomUUID();
        await db.execute(sql`INSERT INTO send_requests (chat_id, idempotency_key, request_hash, model)
            SELECT chat_id, ${stale}, request_hash, model FROM send_requests WHERE chat_id = ${id} AND idempotency_key = ${key}`);
        assert.equal((await http(route, "owner", body, stale)).status, 409);
        await db.execute(sql`UPDATE send_requests SET created_at = now() - interval '11 minutes' WHERE idempotency_key = ${stale}`);
        assert.equal((await http(route, "owner", body, stale)).status, 503);
        assert.equal(generations, 2);
    });
});
