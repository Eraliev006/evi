import {BadRequestException, Injectable, ServiceUnavailableException} from "@nestjs/common";
import type {Message} from "@ev/contracts";
import { ModelService } from "../model/model.service.js";
import { config } from "../../config.js";
import { OllamaError } from "../../agent/providers/ollama.errors.js";
import { runAgent } from "../../agent/loop.js";
import { readFileTool } from "../../agent/tools/read-file.js";
import { ChatRepository } from "./chat.repository.js";


@Injectable()
export class ChatService {
    constructor(
        private readonly modelService: ModelService,
        private readonly repository: ChatRepository,
    ) {}
    async createChat(userId: string, title?: string): Promise<string> {
        const chatTitle = (title ?? "New chat").replace(/\s+/g, " ");
        return this.repository.create(userId, chatTitle);
    }

    async reply(messages: Message[], model?: string, chatId?: string): Promise<Message> {
        const lastMessage = messages.at(-1);

        if (lastMessage?.role !== "user" || !lastMessage?.content.trim()) {
            throw new BadRequestException("Message's role must be user and lenght != 0")
        }        
        const finalModel = model ?? config.ollamaModel;
        const response = await this.modelService.getModels();

        if (response.models.some(n => n.id === finalModel)) {
            try {
                const answers = await runAgent(messages, finalModel, [readFileTool]);
                const lastAnswer = answers.at(-1)
                if (!lastAnswer) {
                    throw new Error("Agent returned no messages")
                }
                return lastAnswer
            } catch (error) {
                if (error instanceof OllamaError) {
                    if (error.status === 404) throw this.unknownModel(finalModel);
                    throw new ServiceUnavailableException(error.message);
                }
                throw error;
            }
        }
        else {
            if (model !== undefined) {
                throw this.unknownModel(model);
            }
            throw new ServiceUnavailableException(
                `Модель по умолчанию ${finalModel} не установлена. Поставь её: ollama pull ${finalModel}`
            );
        }
    }

    private unknownModel(model: string): BadRequestException {
        return new BadRequestException({
            statusCode: 400,
            message: "Validation failed",
            errors: [{path: ["model"], message: `Модели ${model} нет на сервере`}],
        });
    }
}
