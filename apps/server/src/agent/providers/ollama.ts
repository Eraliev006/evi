import {config} from '../../config.js';
import type {Message} from '@ev/contracts';

type OllamaChatResponse = {
    message: {
        role: string;
        content: string;
    };
};

export async function chat(messages: Message[]): Promise<Message> {
    let response: Response;
    const requestBody = {
        model: config.ollamaModel,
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
        throw new Error(`Не удалось подключиться к Ollama по адресу ${config.ollamaUrl}. Она запущена?`, { cause: error });
    }
    if (!response.ok) {
        const body = await response.text();
        throw new Error(`Ollama ответила ${response.status}: ${body}`);
    }
    const data: OllamaChatResponse = await response.json();

    return {
        role: 'assistant',
        content: data.message.content
    };
}