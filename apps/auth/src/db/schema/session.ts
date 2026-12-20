import { boolean, snakeCase, text, timestamp, uuid } from "drizzle-orm/pg-core";
import { users } from "./user.js";


export const sessions = snakeCase.table("sessions", {
    id: uuid().primaryKey().notNull().defaultRandom(),
    userId: uuid().notNull().references(() => users.id, {onDelete: "cascade"}),
    tokenHash: text().notNull().unique(),
    isRevoked: boolean().default(false).notNull(),
    lastActivityAt: timestamp({withTimezone: true}).notNull(),
    expiresAt: timestamp({withTimezone: true}).notNull(),
    createdAt: timestamp({withTimezone: true}).notNull().defaultNow()
})

export type NewSession = typeof sessions.$inferInsert;
export type Session = typeof sessions.$inferSelect;