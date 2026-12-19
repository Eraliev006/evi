import { pgEnum, smallint, snakeCase, text, timestamp, unique, uuid, varchar } from "drizzle-orm/pg-core";
import { chats } from "./chat.js";
import { messages } from "./message.js";


export const sendRequestStatuses = pgEnum("send_requests_statuses", [
    'processing',
    'completed',
    'failed'
])

export const sendRequests = snakeCase.table("send_requests", {
    id: uuid().primaryKey().defaultRandom(),
    chatId: uuid().notNull().references(() => chats.id, {onDelete: "cascade"}),
    idempotencyKey: uuid().notNull(),
    requestHash: text().notNull(),
    model: varchar().notNull(),
    status: sendRequestStatuses().notNull().default('processing'),
    userMessageId: uuid().references(() => messages.id),
    assistantMessageId: uuid().references(() => messages.id),
    createdAt: timestamp({withTimezone: true}).notNull().defaultNow(),
    errorCode: text(),
    errorStatus: smallint(),
    errorMessage: text(),
}, (table) => [
    unique("uq_idempotency_key_and_chatId").on(table.chatId, table.idempotencyKey)
])

export type SendRequestRecord = typeof sendRequests.$inferSelect;
export type NewSendRequestRecord = typeof sendRequests.$inferInsert;