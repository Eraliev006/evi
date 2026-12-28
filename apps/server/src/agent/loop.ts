import type { Message } from "@ev/contracts";
import type { Tool } from "./tools/tools.js";
import { config } from "../config.js";
import { chat } from "./providers/ollama.js";

export async function runAgent(messages: Message[], model: string, tools: Tool[]): Promise<Message[]> {
    const history = [...messages];
    const deadline = AbortSignal.timeout(150_000);
    const newMessages: Message[] = [];

    for(let i = 0; i < config.agentMaxStep; i++) {
        const reply = await chat(
            history,
            model,
            tools.map(tool => tool.definition),
            deadline,
        )
        history.push(reply); newMessages.push(reply);

        if (!reply.toolsCalled?.length) {
            return newMessages
        }

        for (const tool of reply.toolsCalled) {
            const calledTool = tools.find(t => tool.name === t.definition.name)
            const result = calledTool ? await calledTool?.execute(tool.arguments) :  `Error: unknown tool ${tool.name}`
            const msg: Message = {
                role: "tool",
                toolName: tool.name,
                toolCallId: tool.id,
                content: result
            }
            history.push(msg); newMessages.push(msg)
        }
    }
    throw new Error(`Agent stopped: reached the limit of ${config.agentMaxStep} steps`);
}