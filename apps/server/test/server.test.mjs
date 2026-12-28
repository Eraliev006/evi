import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { NestFactory } from "@nestjs/core";
import { SendMessageSchema } from "@ev/contracts";

Object.assign(process.env, {
    AUTH_URL: "http://auth.invalid", DATABASE_URL: "postgres://localhost:1/test",
    OLLAMA_URL: "http://ollama.invalid", OLLAMA_MODEL: "local",
});
const { AppModule } = await import("../src/app.module.ts");
const { runAgent } = await import("../src/agent/loop.ts");
const { ModelService } = await import("../src/modules/model/model.service.ts");
const { AuthClientService } = await import("../src/modules/auth/auth-client.service.ts");
const { MessageService } = await import("../src/modules/message/message.service.ts");
const input = [{ role: "user", content: "hello" }];

test("Nest resolves the chat pipeline", async t => {
    const app = await NestFactory.create(AppModule, { logger: false, abortOnError: false });
    t.after(() => app.close());
    await app.init();
    assert.ok(app.get(MessageService));
});

test("catalog accepts minimal and extended tags", async t => {
    t.mock.method(globalThis, "fetch", async (url, options) => {
        assert.equal(url, "http://ollama.invalid/api/tags");
        assert.ok(options.signal instanceof AbortSignal);
        return Response.json({ models: [
            { name: "local", model: "local", details: { family: "qwen3" } },
            { name: "extra", capabilities: ["tools", "vision"], details: { context_length: 4096 } },
        ] });
    });
    assert.deepEqual(await new ModelService().getModels(), {
        defaultModel: "local",
        models: [
            { id: "local", name: "local", capabilities: [], contextLength: null },
            { id: "extra", name: "extra", capabilities: ["tools"], contextLength: 4096 },
        ],
    });
});

test("provider failures become 503 without leaking URLs or response bodies", async t => {
    const mock = t.mock.method(globalThis, "fetch");
    for (const response of [
        new Response("sensitive", { status: 500 }), new Response("{"), Response.json({ models: [{}] }),
    ]) {
        mock.mock.mockImplementation(async () => response);
        await assert.rejects(new ModelService().getModels(), error =>
            error.status === 503 && !/sensitive|ollama.invalid/.test(error.message));
    }
});

test("empty tool calls finish once, without advertising tools", async t => {
    const mock = t.mock.method(globalThis, "fetch", async (_, options) => {
        assert.ok(options.signal instanceof AbortSignal);
        assert.equal(JSON.parse(options.body).tools, undefined);
        return Response.json({ message: { role: "assistant", content: "ok", tool_calls: [] } });
    });
    assert.deepEqual(await runAgent(input, "local", []), [{ role: "assistant", content: "ok" }]);
    assert.equal(mock.mock.callCount(), 1);
});

test("chat rejects tool history and unsolicited tool requests", async t => {
    assert.equal(SendMessageSchema.safeParse({ messages: [{ role: "tool", content: "x" }, ...input] }).success, false);
    assert.equal(SendMessageSchema.safeParse({ messages: [{ ...input[0], toolsCalled: [] }] }).success, false);
    t.mock.method(globalThis, "fetch", async () => Response.json({ message: {
        role: "assistant", content: "", tool_calls: [{ function: { name: "read_file", arguments: {} } }],
    } }));
    await assert.rejects(runAgent(input, "local", []), /Unexpected tool request/);
});

test("session validation distinguishes rejected credentials from unavailable Auth", async t => {
    const auth = new AuthClientService();
    const mock = t.mock.method(globalThis, "fetch");
    for (const [status, expected] of [[401, 401], [503, 503], [200, 503]]) {
        mock.mock.mockImplementation(async () => Response.json({}, { status }));
        await assert.rejects(auth.validateSession("fixture"), { status: expected });
    }
    const session = { userId: randomUUID(), sessionId: randomUUID() };
    mock.mock.mockImplementation(async () => Response.json(session));
    assert.deepEqual(await auth.validateSession("fixture"), session);
});

test("ownership is checked before history or replay", async () => {
    const service = new MessageService(null, {
        async getOwnedChat() { throw Object.assign(new Error("Missing"), { status: 404 }); },
    });
    await assert.rejects(service.getMessages("other", "chat"), { status: 404 });
    await assert.rejects(service.reply(input, "chat", "key", "other"), { status: 404 });
});

test("HTTP uses Bearer auth, DTO validation and model metadata", async t => {
    const app = await NestFactory.create(AppModule, { logger: false, abortOnError: false });
    t.after(() => app.close());
    await app.listen(0, "127.0.0.1");
    const base = await app.getUrl();
    const sendHttp = globalThis.fetch;
    t.mock.method(globalThis, "fetch", async (url, options) => {
        if (url === "http://auth.invalid/auth/session") {
            assert.equal(options.headers.Authorization, "Bearer fixture");
            return Response.json({ userId: randomUUID(), sessionId: randomUUID() });
        }
        assert.equal(url, "http://ollama.invalid/api/tags");
        return Response.json({ models: [{ name: "local" }] });
    });
    const catalog = await sendHttp(base + "/models");
    assert.equal(catalog.status, 200);
    assert.equal((await catalog.json()).models[0].contextLength, null);
    assert.equal((await sendHttp(base + "/c")).status, 401);
    const result = await sendHttp(base + "/c/" + randomUUID() + "/messages", {
        method: "POST",
        headers: { authorization: "Bearer fixture", "content-type": "application/json", "idempotency-key": randomUUID() },
        body: JSON.stringify({ messages: [] }),
    });
    assert.equal(result.status, 400);
});

test("text payloads retain their original idempotency hash input", () => {
    const parsed = SendMessageSchema.parse({ messages: [{ content: "hello", role: "user" }] });
    assert.equal(JSON.stringify(parsed.messages), JSON.stringify(input));
});

test("overload rejects extra work and releases capacity after failure", async () => {
    const { promise, resolve } = Promise.withResolvers();
    const service = new MessageService(
        { getModels: async () => { await promise; throw new Error("offline"); } },
        { getOwnedChat: async () => ({}) }, null, { findByKey: async () => undefined },
    );
    const send = () => service.reply(input, "chat", randomUUID(), "owner");
    const pending = [send(), send()];
    await assert.rejects(send(), { status: 429 });
    resolve();
    await Promise.all(pending.map(p => assert.rejects(p, /offline/)));
    await assert.rejects(send(), /offline/);
});
