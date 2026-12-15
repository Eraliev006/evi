import { index, smallint, snakeCase, timestamp, uuid, varchar } from "drizzle-orm/pg-core";


export const loginCodes = snakeCase.table("login_codes", {
    id: uuid().primaryKey().defaultRandom(),
    codeHash: varchar({length: 255}).notNull(),
    attempts: smallint().notNull().default(0),
    createdAt: timestamp({ withTimezone: true }).notNull().defaultNow(),
    email: varchar({length: 255}).notNull(),
    expiresAt: timestamp({ withTimezone: true }).notNull(),
    usedAt: timestamp({ withTimezone: true }),
}, (table) => [
    index("ix_login_codes_email").on(table.email)
])