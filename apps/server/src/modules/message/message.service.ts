import { ChatMessagesResponseSchema, MessageSchema } from "@ev/contracts";
import type { ChatMessagesResponse, Message } from "@ev/contracts";
import { BadRequestException, ConflictException, HttpException, Injectable, ServiceUnavailableException } from "@nestjs/common";
import { config } from "../../config.js";
import { runAgent } from "../../agent/loop.js";
import { readFileTool } from "../../agent/tools/read-file.js";
import { OllamaError } from "../../agent/providers/ollama.errors.js";
import { ModelService } from "../model/model.service.js";
import { ChatService } from "../chat/chat.service.js";
import { MessageRepository } from "./message.repository.js";
import { createHash } from "node:crypto";
import { SendRequestRepository } from "./send-request.repository.js";
import { DbService } from "../../db/db.service.js";
import type { DbTransaction } from "../../db/db.service.js";
import type { SendRequestRecord } from "../../db/schema/send-request.js";

@Injectable()
export class MessageService {
    constructor(
        private readonly modelService: ModelService,
        private readonly chatService: ChatService,
        private readonly repository: MessageRepository,
        private readonly sendRequestRepository: SendRequestRepository,
        private readonly dbService: DbService,
    ) { }

    async getMessages(userId: string, chatId: string): Promise<ChatMessagesResponse> {
        await this.chatService.getOwnedChat(userId, chatId);
        const rows = await this.repository.findByChatId(chatId);
        return ChatMessagesResponseSchema.parse({
            messages: rows.map(row => ({ id: row.id, role: row.role, content: row.content })),
        });
    }

    private async resolveExistingRequest(
        existing: SendRequestRecord,
        requestHash: string,
    ): Promise<Message> {
        if (existing.requestHash !== requestHash) {
            throw new ConflictException(
                "Idempotency-Key was already used for a different request",
            );
        }

        if (existing.status === "processing") {
            throw new ConflictException("Request is still processing");
        }

        if (existing.status === "failed") {
            throw new HttpException(
                {
                    code: existing.errorCode ?? "generation_failed",
                    message: existing.errorMessage ?? "Generation failed",
                },
                existing.errorStatus ?? 500,
            );
        }

        if (existing.status !== "completed") {
            throw new Error("Unexpected send request status");
        }

        if (!existing.assistantMessageId) {
            throw new Error("Completed request has no assistant message ID");
        }

        const assistant = await this.repository.findById(
            existing.assistantMessageId,
        );

        if (!assistant || assistant.role !== "assistant") {
            throw new Error("Completed request has no valid assistant message");
        }

        return MessageSchema.parse({
            role: "assistant",
            content: assistant.content,
        });
    }

    async reply(messages: Message[], chatId: string, idempotencyKey: string,userId: string, model?: string): Promise<Message> {
        const payload = JSON.stringify({
            messages,
            model: model ?? null,
        });

        const requestHash = createHash("sha256")
            .update(payload)
            .digest("hex");

        await this.chatService.getOwnedChat(
            userId, chatId
        )

        const lastMessage = messages.at(-1);

        if (lastMessage?.role !== "user" || !lastMessage?.content.trim()) {
            throw new BadRequestException("Message's role must be user and length != 0")
        }

        const existing = await this.sendRequestRepository.findByKey(
            chatId,
            idempotencyKey,
        );

        if (existing) {
            return this.resolveExistingRequest(existing, requestHash);
        }

        const finalModel = model ?? config.ollamaModel;
        const response = await this.modelService.getModels();
        const db = this.dbService.getDb();

        if (response.models.some(n => n.id === finalModel)) {
            const sendRequest = await db.transaction(async (tx: DbTransaction) => {
                const request = await this.sendRequestRepository.tryCreate({
                    chatId,
                    idempotencyKey,
                    requestHash,
                    model: finalModel,
                }, tx);
                if (!request) {
                    return undefined;
                }
                const userMessage = await this.repository.create({
                    chatId,
                    role: "user",
                    content: lastMessage.content,
                }, tx);

                await this.sendRequestRepository.attachUserMessage(
                    request.id,
                    userMessage.id,
                    tx
                )

                return request;

            });
            if (!sendRequest) {
                const concurrentRequest = await this.sendRequestRepository.findByKey(
                    chatId,
                    idempotencyKey,
                );

                if (!concurrentRequest) {
                    throw new Error("Conflicting send request was not found");
                }

                return this.resolveExistingRequest(concurrentRequest, requestHash);
            }

            try {
                const answers = await runAgent(messages, finalModel, [readFileTool]);
                const lastAnswer = answers.at(-1)
                if (!lastAnswer) {
                    throw new Error("Agent returned no messages")
                }
                const reply = MessageSchema.parse(lastAnswer);
                await db.transaction(async (tx) => {
                    const assistant = await this.repository.create({
                        chatId,
                        role: "assistant",
                        content: reply.content,
                    }, tx);

                    await this.sendRequestRepository.complete(
                        sendRequest.id,
                        assistant.id,
                        tx,
                    );
                });

                return reply;
            } catch (error) {
                let status = 500;
                let code = "generation_failed";
                let message = "Failed to generate a response";

                if (error instanceof OllamaError) {
                    if (error.status === 404) {
                        status = 400;
                        code = "unknown_model";
                        message = `Модели ${finalModel} нет на сервере`;
                    } else {
                        status = 503;
                        code = "model_unavailable";
                        message = "Model service is unavailable";
                    }
                }

                await this.sendRequestRepository.fail(
                    sendRequest.id,
                    code,
                    message,
                    status,
                );

                throw new HttpException({ code, message }, status);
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
            errors: [{ path: ["model"], message: `Модели ${model} нет на сервере` }],
        });
    }
}