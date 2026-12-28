import { Injectable } from "@nestjs/common";
import { DbService } from "../../db/db.service.js";
import { chats } from "../../db/schema/index.js";
import { and, desc, eq } from "drizzle-orm";
import type { Chat as ChatRecord } from "../../db/schema/chat.js";


@Injectable()
export class ChatRepository {
    private readonly db: ReturnType<DbService["getDb"]>;

    constructor(readonly dbService: DbService) {
        this.db = dbService.getDb();
    }

    async create(userId: string, title: string ): Promise<string> {
        const query = await this.db.insert(chats).values({
            title: title,
            userId: userId,
        }).returning({id: chats.id})
        
        const result = query.at(0);
        if (!result) {
            throw new Error("Chat is not created")
        }
        return result.id
    }

    async findOwnedById(userId: string, chatId: string): Promise<ChatRecord | undefined> {
        const rows = await this.db
        .select()
        .from(chats)
        .where(and(
            eq(chats.userId, userId),
            eq(chats.id, chatId)
        ));
        return rows.at(0);
    }

    async getChatsByUserId(userId: string): Promise<ChatRecord[]> {
        const rows = await this.db
            .select()
            .from(chats)
            .where(eq(chats.userId, userId))
            .orderBy(desc(chats.updatedAt), desc(chats.id));
        return rows;
    }
}