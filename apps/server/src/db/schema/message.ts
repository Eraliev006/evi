import { index, jsonb, pgEnum, snakeCase, text, timestamp, uuid, varchar } from "drizzle-orm/pg-core";
import { chats } from "./chat.js";

export const messageRole = pgEnum("message_role", [
    "user",
    "assistant",
    "tool"
])

export const messages = snakeCase.table("messages",  {
    id: uuid().primaryKey().defaultRandom(),
    role: messageRole().notNull(),
    content: text().notNull(),
    chatId: uuid().notNull().references(() => chats.id, {onDelete: "cascade"}),
    createdAt: timestamp({withTimezone: true}).notNull().defaultNow(),
    tool_calls: jsonb(),
    tool_call_id: varchar({length: 255})
}, (table) => [
    index("ix_messages_chat_id").on(table.chatId),
])

export type MessageRecord = typeof messages.$inferSelect;
export type NewMessageRecord = typeof messages.$inferInsert;
