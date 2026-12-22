import { Injectable } from "@nestjs/common";
import { and, eq, gt, sql } from "drizzle-orm";
import { DbService, DbTransaction } from "../../db/db.service.js";
import { sessions } from "../../db/schema/session.js";
import type { NewSession, Session } from "../../db/schema/session.js";

type CreateSessionInput = Pick<NewSession, "userId" | "tokenHash">;

@Injectable()
export class SessionRepository {
    private readonly db: ReturnType<DbService["getDb"]>;

    constructor(dbService: DbService) {
        this.db = dbService.getDb();
    }

    async create(input: CreateSessionInput, tx: DbTransaction): Promise<Session> {
        const rows = await tx.insert(sessions).values({
            userId: input.userId,
            tokenHash: input.tokenHash,
            createdAt: sql`now()`,
            lastActivityAt: sql`now()`,
            expiresAt: sql`now() + interval '30 days'`,
        }).returning();

        return rows[0]!;
    }

    async findByTokenHash(tokenHash: string): Promise<Session | undefined> {
        const rows = await this.db.select().from(sessions)
            .where(eq(sessions.tokenHash, tokenHash));

        return rows.at(0);
    }

    async tryTouchActive(tokenHash: string): Promise<Session | undefined> {
        const rows = await this.db.update(sessions)
            .set({ lastActivityAt: sql`now()` })
            .where(and(
                eq(sessions.tokenHash, tokenHash),
                eq(sessions.isRevoked, false),
                gt(sessions.expiresAt, sql`now()`),
                gt(sessions.lastActivityAt, sql`now() - interval '7 days'`),
            ))
            .returning();

        return rows.at(0);
    }

    async revoke(userId: string, sessionId: string): Promise<boolean> {
        const rows = await this.db.update(sessions)
            .set({ isRevoked: true })
            .where(and(
                eq(sessions.id, sessionId),
                eq(sessions.userId, userId),
                eq(sessions.isRevoked, false),
            ))
            .returning({ id: sessions.id });

        return rows.length > 0;
    }

    async revokeAllForUser(userId: string): Promise<number> {
        const rows = await this.db.update(sessions)
            .set({ isRevoked: true })
            .where(and(
                eq(sessions.userId, userId),
                eq(sessions.isRevoked, false),
            ))
            .returning({ id: sessions.id });

        return rows.length;
    }

    async findActiveAndUpdateActivity(tokenHash: string): Promise<Session | undefined> {
        const result = await this.db.update(sessions)
            .set({
                lastActivityAt: sql`now()`
            })
            .where(and(
                eq(sessions.tokenHash, tokenHash),
                eq(sessions.isRevoked, false),
                gt(sessions.lastActivityAt, sql`now() - interval '7 days'`),
                gt(sessions.expiresAt, sql`now()`),
            ))
            .returning()
        
        return result.at(0)
    }
}
