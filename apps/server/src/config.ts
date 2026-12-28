import { z } from "zod";

const serviceUrl = z.url({ protocol: /^https?$/ }).refine(value => {
    if (!URL.canParse(value)) return false;
    const url = new URL(value);
    return !url.username && !url.password && !url.search && !url.hash;
}).transform(value => value.replace(/\/+$/, ""));

const env = z.object({
    DATABASE_URL: z.url({ protocol: /^postgres(ql)?$/ }),
    AUTH_URL: serviceUrl,
    OLLAMA_URL: serviceUrl.default("http://localhost:11434"),
    OLLAMA_MODEL: z.string().trim().min(1).default("qwen3:8b"),
    PORT: z.coerce.number().int().min(1).max(65535).default(8080),
    AGENT_MAX_STEP: z.coerce.number().int().positive().max(100).default(10),
}).safeParse(process.env);

if (!env.success) {
    const names = env.error.issues.map(issue => issue.path.join("."));
    throw new Error("Invalid server settings: " + names.join(", "));
}

export const config = {
    ollamaUrl: env.data.OLLAMA_URL,
    ollamaModel: env.data.OLLAMA_MODEL,
    port: env.data.PORT,
    agentMaxStep: env.data.AGENT_MAX_STEP,
    dbUrl: env.data.DATABASE_URL,
    authUrl: env.data.AUTH_URL,
};
