import { config } from '../../config.js';
import { type Message, type Model, type Capability, CapabilitySchema } from '@ev/contracts';
import { OllamaError } from './ollama.errors.js';

type OllamaChatResponse = {
    message: {
        role: string;
        content: string;
    };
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

export async function chat(messages: Message[], model?: string): Promise<Message> {
    let response: Response;
    const requestBody = {
        model: model,
        messages: messages.map(msg => ({
            role: msg.role,
            content: msg.content,
            tool_name: msg.toolName || undefined
        })),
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

    return {
        role: 'assistant',
        content: data.message.content
    };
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