function required(envName: string): string {
    const value = process.env[envName];
    if (!value) {
        throw new Error(`${envName} is not set`);
    }
    return value
}


const ollamaUrl = process.env.OLLAMA_URL || "http://localhost:11434";
const ollamaModel = process.env.OLLAMA_MODEL || "qwen3:8b";
const port = process.env.PORT || 8080;
const workspacePath = required("WORKSPACE_PATH")
const agentMaxStep = process.env.AGENT_MAX_STEP || 10;
const databaseUrl = required("DATABASE_URL")
const authUrl = required("AUTH_URL")

export const config = {
    ollamaUrl: ollamaUrl,
    ollamaModel: ollamaModel,
    port: Number(port),
    workspacePath: workspacePath,
    agentMaxStep: Number(agentMaxStep),
    dbUrl: databaseUrl,
    authUrl: authUrl,
}