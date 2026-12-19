import { Injectable, NotFoundException } from "@nestjs/common";
import { ChatRepository } from "./chat.repository.js";
import type { Chat } from "../../db/schema/chat.js";


@Injectable()
export class ChatService {
    constructor(
        private readonly repository: ChatRepository,
    ) {}

    async createChat(userId: string, title?: string): Promise<string> {
        const chatTitle = (title ?? "New chat").replace(/\s+/g, " ");
        return this.repository.create(userId, chatTitle);
    }

    async getOwnedChat(userId: string, chatId: string): Promise<Chat> {
        const chat = await this.repository.findOwnedById(userId, chatId)

        if (!chat) {
            throw new NotFoundException(`Chat not found`)
        }
        return chat
    }
}
