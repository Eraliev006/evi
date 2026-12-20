import { snakeCase, text, timestamp, uuid, varchar } from "drizzle-orm/pg-core";


export const users = snakeCase.table("users", {
    id: uuid("id").primaryKey().defaultRandom(),
    username: varchar({length: 255}),
    email: text().notNull().unique(),
    createdAt: timestamp({withTimezone: true}).notNull().defaultNow()
})

export type User = typeof users.$inferSelect;
export type NewUser = typeof users.$inferInsert;
