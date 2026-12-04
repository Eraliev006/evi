import { config } from '../../config.js';
import { type Message, type Model, type Capability, CapabilitySchema } from '@ev/contracts';
import { OllamaError } from './ollama.errors.js';
import { randomUUID } from 'node:crypto';
import type { ToolDefinition } from '../tools/tools.js';

type OllamaToolCall = {
    id?: string,
    function: {
        name: string, 
        arguments: Record<string, unknown>
    }
}

type OllamaTool = {
    type: "function",
    function: {
        name: string,
        description: string,
        parameters: Record<string, unknown>
    }
}

type OllamaMessage = {
    role: string;
    content: string;
    tool_calls?: OllamaToolCall[];
}

type OllamaChatResponse = {
    message: OllamaMessage
};

type OllamaModelResponse = {
    models:
    {
        name: string,
        model: string,
        details: {
            context_length: number
        },
        capabilities: string[]
    }[]
};

function toMessage(inputMessage: OllamaChatResponse): Message {
    const message: OllamaMessage = inputMessage.message;

    if (!message.tool_calls) {
        return {
            role: "assistant",
            content: message.content
        }
    }
    return {
        role: 'assistant',
        content: message.content,
        toolsCalled: message.tool_calls.map(tool => ({
            id: tool.id ?? randomUUID(),
            name: tool.function.name,
            arguments: tool.function.arguments
        }))
    }
}

function toOllamaTool(tool: ToolDefinition): OllamaTool {
    return {
        type: "function",
        function: {
            name: tool.name,
            description: tool.description,
            parameters: tool.parameters
        }
    }
}

export async function chat(messages: Message[], model?: string, tools?: ToolDefinition[]): Promise<Message> {
    let response: Response;
    const requestBody = {
        model: model,
        messages: messages.map(msg => ({
            role: msg.role,
            content: msg.content,
            tool_name: msg.toolName || undefined,
            tool_call_id: msg.toolCallId,
            tool_calls: msg.toolsCalled?.map(call => ({
                id: call.id,
                function: {
                    name: call.name,
                    arguments: call.arguments
                }
            }))
        })),
        tools: tools?.map(toOllamaTool),
        think: false,
        stream: false
    }
    try {
        response = await fetch(`${config.ollamaUrl}/api/chat`, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify(requestBody)
        });
    }
    catch (error) {
        throw new OllamaError(`Не удалось подключиться к Ollama по адресу ${config.ollamaUrl}. Она запущена?`, undefined, { cause: error });
    }
    if (!response.ok) {
        const body = await response.text();
        throw new OllamaError(`Ollama ответила ${response.status}: ${body}`, response.status);
    }
    const data: OllamaChatResponse = await response.json();

    return toMessage(data)
}

function isCapability(arg: string): arg is Capability {
    return CapabilitySchema.safeParse(arg).success
}

export async function getModels(): Promise<Model[]> {
    let response: Response;
    try {
        response = await fetch(`${config.ollamaUrl}/api/tags`)
    } catch (error) {
        throw new OllamaError(`Не удалось подключиться к Ollama по адресу ${config.ollamaUrl}`, undefined, { cause: error })
    }
    if (!response.ok) {
        const body = await response.text();
        throw new OllamaError(`Ollama ответила ${response.status}: ${body}`, response.status);
    }


    const result: OllamaModelResponse = await response.json()

    return result["models"].map(m =>
    ({
        id: m.model,
        name: m.name,
        capabilities: m.capabilities.filter(isCapability),
        contextLength: m.details.context_length
    })
    )
}