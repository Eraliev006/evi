import { SessionResponseSchema } from "@ev/contracts";
import type { SessionResponse } from "@ev/contracts";
import { Injectable, UnauthorizedException } from "@nestjs/common";
import { SessionRepository } from "./session.repository.js";
import { createHash } from "node:crypto";


export type SessionContext = SessionResponse;

@Injectable()
export class SessionService {
    constructor(
        private readonly repository: SessionRepository
    ) {}

    async validateSession(token: string): Promise<SessionContext> {
        const tokenHash = createHash("sha256")
            .update(token)
            .digest("hex");

        const session = await this.repository.findActiveAndUpdateActivity(tokenHash)
        if (!session) {
            throw new UnauthorizedException("Invalid token or expired")
        }

        return SessionResponseSchema.parse({
            userId: session.userId,
            sessionId: session.id,
        });
    }

    async logout(userData: SessionContext): Promise<void> {
        await this.repository.revoke(userData.userId, userData.sessionId)
    }
}