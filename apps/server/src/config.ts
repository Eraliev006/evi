
const ollamaUrl = process.env.OLLAMA_URL || "http://localhost:11434";
const ollamaModel = process.env.OLLAMA_MODEL || "qwen3:8b";
const port = process.env.PORT || 8080;
const workspacePath = process.env.WORKSPACE_PATH
const agentMaxStep = process.env.AGENT_MAX_STEP || 10;

if (!workspacePath) {
    throw new Error("WORKSPACE_PATH is not set")
}

export const config = {
    ollamaUrl: ollamaUrl,
    ollamaModel: ollamaModel,
    port: Number(port),
    workspacePath: workspacePath,
    agentMaxStep: Number(agentMaxStep)
}