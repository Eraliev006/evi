import { Injectable } from "@nestjs/common";
import { DbService } from "../../db/db.service.js";
import { chats } from "../../db/schema/index.js";


@Injectable()
export class ChatRepository {
    constructor(private readonly db: DbService) {}

    async create(userId: string, title: string ): Promise<string> {
        const db = this.db.getDb();

        const query = await db.insert(chats).values({
            title: title,
            userId: userId,
        }).returning({id: chats.id})
        
        const result = query.at(0);
        if (!result) {
            throw new Error("Chat is not created")
        }
        return result.id
    }

    async delete(chatId: string) {}
}