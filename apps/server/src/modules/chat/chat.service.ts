import { CreateChatResponseSchema, ResponseChatsSchema } from "@ev/contracts";
import type { CreateChatResponse, ResponseChats } from "@ev/contracts";
import { Injectable, NotFoundException } from "@nestjs/common";
import type { Chat as ChatRecord } from "../../db/schema/chat.js";
import { ChatRepository } from "./chat.repository.js";

@Injectable()
export class ChatService {
    constructor(private readonly repository: ChatRepository) {}

    async createChat(userId: string, title?: string): Promise<CreateChatResponse> {
        const chatTitle = (title ?? "New chat").replace(/\s+/g, " ");
        const id = await this.repository.create(userId, chatTitle);
        return CreateChatResponseSchema.parse({ id });
    }

    async getOwnedChat(userId: string, chatId: string): Promise<ChatRecord> {
        const chat = await this.repository.findOwnedById(userId, chatId);
        if (!chat) {
            throw new NotFoundException("Chat not found");
        }
        return chat;
    }

    async getChats(userId: string): Promise<ResponseChats> {
        const chats = await this.repository.getChatsByUserId(userId);
        return ResponseChatsSchema.parse({
            chats: chats.map(chat => ({
                id: chat.id,
                title: chat.title,
                userId: chat.userId,
                isPinned: chat.isPinned,
                createdAt: chat.createdAt.toISOString(),
                updatedAt: chat.updatedAt.toISOString(),
                archivedAt: chat.archivedAt?.toISOString() ?? null,
            })),
        });
    }
}
