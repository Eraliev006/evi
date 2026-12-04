import {BadRequestException, Injectable, ServiceUnavailableException} from "@nestjs/common";
import type {Message} from "@ev/contracts";
import {runAgent} from "../../agent/loop.js";
import {readFileTool} from "../../agent/tools/read-file.js";
import { ModelService } from "../model/model.service.js";
import { config } from "../../config.js";
import { OllamaError } from "../../agent/providers/ollama.errors.js";

@Injectable()
export class ChatService {
    constructor(private readonly modelService: ModelService) {}

    async reply(messages: Message[], model: string | undefined): Promise<Message> {
        const finalModel = model ?? config.ollamaModel;
        const response = await this.modelService.getModels();

        if (response.models.some(n => n.id === finalModel)) {
            try {
                const newMessages = await runAgent(messages, finalModel, [readFileTool]);
                // The client shows one reply per request, so it gets the final answer only.
                const answer = newMessages.at(-1);
                if (!answer) throw new Error("Agent returned no messages");
                return answer;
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
