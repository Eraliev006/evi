import { HttpException, HttpStatus, Injectable, InternalServerErrorException, ServiceUnavailableException, UnauthorizedException } from "@nestjs/common";
import { EmailService } from "../email/email.service.js";
import { EmailCodeRepository } from "./email-code.repository.js";
import { createHash, randomBytes, randomInt } from "node:crypto";
import * as argon2 from "argon2";

import { ResponseCodeSchema, VerifyCodeResponseSchema } from "@ev/contracts";
import { DbService } from "../../db/db.service.js";
import { UserRepository } from "./user.repository.js";
import { SessionRepository } from "./session.repository.js";

import type {VerifyCodeResponse, ResponseCode} from "@ev/contracts";

@Injectable()
export class AuthService {
    constructor(
        private readonly emailService: EmailService,
        private readonly repository: EmailCodeRepository,
        private readonly dbService: DbService,
        private readonly userRepository: UserRepository,
        private readonly sessionRepository: SessionRepository,
    ) { }

    // Bound expensive password hashing across addresses on this single-host deployment.
    private readonly recentRequests: number[] = [];

    private checkCapacity(): void {
        const now = Date.now();
        while (this.recentRequests.length && this.recentRequests[0] <= now - 60_000) {
            this.recentRequests.shift();
        }
        if (this.recentRequests.length >= 20) {
            const retryAfter = Math.ceil((this.recentRequests[0] + 60_000 - now) / 1000);
            throw new HttpException({ message: "Too many login requests", retryAfter }, HttpStatus.TOO_MANY_REQUESTS);
        }
        this.recentRequests.push(now);
    }

    async requestCode(email: string): Promise<ResponseCode> {
        this.checkCapacity();
        const code = randomInt(0, 1_000_000).toString().padStart(6, "0");
        const codeHash = await argon2.hash(code);

        const newCode = await this.repository.tryCreate(
            {email,codeHash}
        )
        if (newCode) {
            try{
                await this.emailService.sendLoginCode(email, code)
            }
            catch {
                throw new ServiceUnavailableException()
            }
            return ResponseCodeSchema.parse({
                message: "Code request accepted",
                retryAfter: 60,
            });
        } else {
            const existed = await this.repository.findByEmail(email)
            if (!existed) {
                throw new InternalServerErrorException()
            }
            const allowedTime = existed.lastSentAt.getTime() + 60_000
            const remainingMs = allowedTime - Date.now()
            const retryAfter = Math.max(0, Math.ceil(remainingMs / 1000))
            throw new HttpException ({ message: "Too many code requests", retryAfter }, HttpStatus.TOO_MANY_REQUESTS)
        }
    }

    async verifyCode(code: string, email: string): Promise<VerifyCodeResponse> {
        this.checkCapacity();
        const existed = await this.repository.findByEmail(email)

        if (!existed) {
            throw new UnauthorizedException("Invalid or expired code")
        }

        if(existed.isUsed) {
            throw new UnauthorizedException("Invalid or expired code")
        }

        if (existed.expiresAt.getTime() <= Date.now()) {
            throw new UnauthorizedException("Invalid or expired code")
        }

        if (existed.attempts >= 5) {
            throw new HttpException("Too many attempts. Request a new code", HttpStatus.TOO_MANY_REQUESTS)
        }

        const isValid = await argon2.verify(existed.codeHash, code)
        if (!isValid) {
            const invalidCode = await this.repository.tryIncrementAttempts(existed.id, existed.version)
            if (!invalidCode) {
                throw new UnauthorizedException("Invalid or expired code")
            }
            if (invalidCode.attempts >= 5) {
                throw new HttpException("Too many attempts. Request a new code", HttpStatus.TOO_MANY_REQUESTS)
            }
            throw new UnauthorizedException("Invalid or expired code")
        }
        const db = this.dbService.getDb();
        const sessionToken = randomBytes(32).toString("base64url");
        const tokenHash = createHash("sha256")
            .update(sessionToken)
            .digest("hex");

        const result = await db.transaction(async (tx) => {
            const isUsed = await this.repository.tryConsume(existed.id, existed.version, tx)
            if (!isUsed) {
                throw new UnauthorizedException("Invalid or expired code")
            }
            const user = await this.userRepository.findOrCreateByEmail(email, tx);
            const session = await this.sessionRepository.create({
                userId: user.id,
                tokenHash: tokenHash
            }, tx)

            return VerifyCodeResponseSchema.parse(
                {
                    sessionToken: sessionToken,
                    user: {
                        id: user.id,
                        email: user.email
                    },
                    expiresAt: session.expiresAt.toISOString()
                }
            )
        });

        return result
    }
}