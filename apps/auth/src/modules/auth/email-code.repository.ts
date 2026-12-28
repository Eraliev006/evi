import { Injectable } from "@nestjs/common";
import { DbService, type DbTransaction } from "../../db/db.service.js";
import { emailCodes } from "../../db/schema/index.js";
import { and, eq, gt, lt, sql } from "drizzle-orm";

import type { EmailCode, NewEmailCode } from  "../../db/schema/index.js";

type SaveEmailCodeInput = Pick<NewEmailCode, "email" | "codeHash">;

@Injectable()
export class EmailCodeRepository {
    private readonly db: ReturnType<DbService['getDb']>
    constructor(readonly dbService: DbService) {
        this.db = dbService.getDb()
    }

    async tryCreate(emailCode: SaveEmailCodeInput): Promise<EmailCode | undefined> {
        const query = await this.db.insert(emailCodes)
            .values({
                email: emailCode.email,
                codeHash: emailCode.codeHash,
                expiresAt: sql`now() + interval '5 minutes'`,
                lastSentAt: sql`now()`,
            })
            .onConflictDoUpdate({
                target: emailCodes.email,
                set: {
                    expiresAt: sql`now() + interval '5 minutes'`,
                    lastSentAt: sql`now()`,
                    codeHash: emailCode.codeHash,
                    version: sql`${emailCodes.version} + 1`,
                    isUsed: false,
                    attempts: 0
                },
                setWhere: sql`${emailCodes.lastSentAt} <= now() - interval '60 seconds'`
            })
            .returning()

        return query.at(0)
    }

    async findByEmail(email: string): Promise<EmailCode | undefined> {
        const rows = await this.db
            .select()
            .from(emailCodes)
            .where(
                eq(emailCodes.email, email),
            );
        return rows.at(0);
    }

    async tryIncrementAttempts(id: string, version: number): Promise<EmailCode | undefined> {
        const result = await this.db
            .update(emailCodes)
            .set({
                attempts: sql`${emailCodes.attempts} + 1`,
            })
            .where(
                and(
                    eq(emailCodes.id, id),
                    eq(emailCodes.version, version),
                    eq(emailCodes.isUsed, false),
                    lt(emailCodes.attempts, 5),
                    gt(emailCodes.expiresAt, sql`now()`)
                )
            ).returning()

        return result.at(0)
    }
    async tryConsume(id: string, version: number, tx: DbTransaction): Promise<EmailCode | undefined> {
        const result = await tx
            .update(emailCodes)
            .set({
                isUsed: true
            })
            .where(
                and(
                    eq(emailCodes.id, id),
                    eq(emailCodes.version, version),
                    eq(emailCodes.isUsed, false),
                    lt(emailCodes.attempts, 5),
                    gt(emailCodes.expiresAt, sql`now()`)
                )
            ).returning()

        return result.at(0)
    }
}
