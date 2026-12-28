import { Injectable } from "@nestjs/common";
import { DbService } from "../../db/db.service.js";
import { sendRequests } from "../../db/schema/send-request.js";

import type {DbTransaction} from "../../db/db.service.js";
import type {
    NewSendRequestRecord,
    SendRequestRecord,
} from "../../db/schema/send-request.js";
import { and, eq, lt, sql } from "drizzle-orm";

@Injectable()
export class SendRequestRepository {
    private readonly db: ReturnType<DbService["getDb"]>
    constructor(readonly dbService: DbService) {
        this.db = dbService.getDb()
    }

    async tryCreate(input: NewSendRequestRecord, tx: DbTransaction): Promise<SendRequestRecord | undefined> {
        const rows = await tx
            .insert(sendRequests)
            .values(input)
            .onConflictDoNothing({
                target: [
                    sendRequests.chatId,
                    sendRequests.idempotencyKey,
                ],
            })
            .returning();

        return rows.at(0);
    }

    async attachUserMessage(
        requestId: string,
        messageId: string,
        tx: DbTransaction,
    ): Promise<void> {
        await tx.update(sendRequests)
        .set({userMessageId: messageId})
        .where(eq(sendRequests.id, requestId))
    }

    async complete(
        requestId: string,
        assistantMessageId: string,
        tx: DbTransaction
    ): Promise<void> {
        const rows = await tx.update(sendRequests)
            .set({ status: "completed", assistantMessageId })
            .where(and(eq(sendRequests.id, requestId), eq(sendRequests.status, "processing")))
            .returning({ id: sendRequests.id });
        if (!rows.length) throw new Error("Send request is no longer active");
    }

    // A retry can close an interrupted send well after the 150-second generation deadline.
    async expireAbandoned(id: string): Promise<SendRequestRecord | undefined> {
        const rows = await this.db.update(sendRequests)
            .set({
                status: "failed",
                errorCode: "generation_failed",
                errorMessage: "Generation was interrupted",
                errorStatus: 503,
            })
            .where(and(
                eq(sendRequests.id, id),
                eq(sendRequests.status, "processing"),
                lt(sendRequests.createdAt, sql`now() - interval '10 minutes'`),
            ))
            .returning();
        return rows.at(0);
    }

    async fail(
        requestId: string,
        errorCode: string,
        errorMsg: string,
        errorStatus: number,
    ): Promise<void> {
        await this.db.update(sendRequests)
            .set({
                status: 'failed',
                errorCode: errorCode,
                errorMessage: errorMsg,
                errorStatus: errorStatus
            })
            .where(and(
                eq(sendRequests.id, requestId),
                eq(sendRequests.status, "processing"),
            ))
    }

    async findByKey(
        chatId: string,
        idempotencyKey: string
    ): Promise<SendRequestRecord | undefined> {
        const result = await this.db
            .select()
            .from(sendRequests)
            .where(and(
                eq(sendRequests.chatId, chatId),
                eq(sendRequests.idempotencyKey, idempotencyKey)
            ))

            return result.at(0)
    }

}