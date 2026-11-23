
const ollamaUrl = process.env.OLLAMA_URL || "http://localhost:11434";
const ollamaModel = process.env.OLLAMA_MODEL || "qwen3:8b";
const port = process.env.PORT || 8080;

export const config = {
    ollamaUrl: ollamaUrl,
    ollamaModel: ollamaModel,
    port: Number(port)
}