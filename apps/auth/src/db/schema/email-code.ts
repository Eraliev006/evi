import { sql } from "drizzle-orm";
import { boolean, check, integer, smallint, snakeCase, text, timestamp, uuid, varchar } from "drizzle-orm/pg-core";

export const emailCodes = snakeCase.table('email_codes', {
    id: uuid().primaryKey().defaultRandom(),
    email: varchar().notNull().unique(),
    codeHash: text().notNull(),
    attempts: smallint().notNull().default(0),
    version: integer().notNull().default(1),
    isUsed: boolean().default(false).notNull(),
    expiresAt: timestamp({withTimezone: true}).notNull(),
    lastSentAt: timestamp({withTimezone: true}).notNull(),
    createdAt: timestamp({withTimezone: true}).notNull().defaultNow()
}, (table) => [
    check("email_codes_attempts_nonnegative", sql`${table.attempts} >= 0`),
    check("email_codes_version_positive", sql`${table.version} >= 1`),
])

export type EmailCode = typeof emailCodes.$inferSelect;
export type NewEmailCode = typeof emailCodes.$inferInsert;