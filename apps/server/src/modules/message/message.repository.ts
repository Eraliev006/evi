import { Injectable } from "@nestjs/common";
import { DbService } from "../../db/db.service.js";
import { messages } from "../../db/schema/message.js";
import type { MessageRecord, NewMessageRecord } from "../../db/schema/message.js";
import { eq, sql } from "drizzle-orm";
import { chats } from "../../db/schema/chat.js";
import type { DbTransaction } from "../../db/db.service.js";

@Injectable()
export class MessageRepository {
    private readonly db: ReturnType<DbService["getDb"]>
    constructor(readonly dbService: DbService) {
        this.db = dbService.getDb()
    }

    async create(message: NewMessageRecord, tx: DbTransaction): Promise<MessageRecord> {
        const query = await tx
        .insert(messages)
        .values(message)
        .returning()

        const created = query.at(0);
        if (!created) {
            throw new Error("Message was not created");
        }

        await tx.update(chats)
            .set({ updatedAt: sql`greatest(${chats.updatedAt}, now())` })
            .where(eq(chats.id, created.chatId));
        return created;
    }
    async findByChatId(chatId: string, ): Promise<MessageRecord[]> {
        const rows = await this.db
        .select()
        .from(messages)
        .where(eq(messages.chatId, chatId))
        .orderBy(messages.createdAt, messages.id)

        return rows;

    }
    async findById(id: string): Promise<MessageRecord | undefined> {
        const result = await this.db
        .select()
        .from(messages)
        .where(eq(
            messages.id, id
        ))

        return result.at(0);
    }
}