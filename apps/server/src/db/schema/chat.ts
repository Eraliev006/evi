import { varchar, uuid, index, timestamp, boolean, snakeCase } from "drizzle-orm/pg-core";
import { users } from "./user.js";

export const chats = snakeCase.table("chats", {
    id: uuid("id").primaryKey().defaultRandom(),
    title: varchar({ length: 255 }).notNull(),
    userId: uuid().notNull().references(() => users.id, { onDelete: "cascade" }),
    isPinned: boolean().default(false).notNull(),
    createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
    updatedAt: timestamp({ withTimezone: true })
        .notNull()
        .defaultNow()
        .$onUpdate(() => new Date()),
    archivedAt: timestamp({ withTimezone: true }),
}, (table) => [
    index("ix_title").on(table.title),
    index("ix_chats_user_id").on(table.userId),
])

export type Chat = typeof chats.$inferSelect;