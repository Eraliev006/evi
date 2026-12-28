import { CapabilitySchema, type Capability, type Message, type Model } from "@ev/contracts";
import { randomUUID } from "node:crypto";
import { z } from "zod";
import { config } from "../../config.js";
import type { ToolDefinition } from "../tools/tools.js";
import { OllamaError } from "./ollama.errors.js";

const TagsSchema = z.object({
    models: z.array(z.object({
        name: z.string().trim().min(1),
        model: z.string().trim().min(1).optional(),
        capabilities: z.array(z.string()).nullish(),
        details: z.object({ context_length: z.int().positive().nullish() }).nullish(),
    })),
});

const ChatSchema = z.object({
    message: z.object({
        role: z.literal("assistant"),
        content: z.string(),
        tool_calls: z.array(z.object({
            id: z.string().optional(),
            function: z.object({
                name: z.string().min(1),
                arguments: z.record(z.string(), z.unknown()),
            }),
        })).nullish(),
    }),
});

async function request<T>(path: string, schema: z.ZodType<T>, options: RequestInit): Promise<T> {
    try {
        const response = await fetch(config.ollamaUrl + path, { ...options, redirect: "error" });
        if (!response.ok) {
            await response.body?.cancel();
            throw new OllamaError("Model service returned an error", response.status);
        }
        const body: unknown = await response.json();
        const result = schema.safeParse(body);
        if (!result.success) throw new OllamaError("Invalid model service response");
        return result.data;
    } catch (cause) {
        if (cause instanceof OllamaError) throw cause;
        throw new OllamaError("Model service is unavailable", undefined, { cause });
    }
}

export async function chat(
    messages: Message[], model: string, tools: ToolDefinition[], signal: AbortSignal,
): Promise<Message> {
    const { message } = await request("/api/chat", ChatSchema, {
        method: "POST",
        signal,
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            model,
            messages: messages.map(msg => ({
                role: msg.role,
                content: msg.content,
                tool_name: msg.toolName,
                tool_call_id: msg.toolCallId,
                tool_calls: msg.toolsCalled?.map(({ id, name, arguments: args }) => ({
                    id, function: { name, arguments: args },
                })),
            })),
            tools: tools.length ? tools.map(definition => ({ type: "function", function: definition })) : undefined,
            think: false,
            stream: false,
        }),
    });

    if (!message.tool_calls?.length) {
        if (!message.content.trim()) throw new OllamaError("Empty model response");
        return { role: "assistant", content: message.content };
    }
    if (!tools.length) throw new OllamaError("Unexpected tool request");
    return {
        role: "assistant",
        content: message.content,
        toolsCalled: message.tool_calls.map(tool => ({
            id: tool.id ?? randomUUID(),
            name: tool.function.name,
            arguments: tool.function.arguments,
        })),
    };
}

function isCapability(value: string): value is Capability {
    return CapabilitySchema.safeParse(value).success;
}

export async function getModels(): Promise<Model[]> {
    const { models } = await request("/api/tags", TagsSchema, { signal: AbortSignal.timeout(4_000) });
    return models.map(entry => ({
        id: entry.model ?? entry.name,
        name: entry.name,
        capabilities: (entry.capabilities ?? []).filter(isCapability),
        contextLength: entry.details?.context_length ?? null,
    }));
}
