
const ollamaUrl = process.env.OLLAMA_URL || "http://localhost:11434";
const ollamaModel = process.env.OLLAMA_MODEL || "qwen3:8b";

export const config = {
    ollamaUrl,
    ollamaModel
}