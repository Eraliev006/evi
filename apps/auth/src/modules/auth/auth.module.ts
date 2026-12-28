import { Module } from "@nestjs/common";
import { EmailModule } from "../email/email.module.js";
import { DbModule } from "../../db/db.module.js";
import { AuthService } from "./auth.service.js";
import { EmailCodeRepository } from "./email-code.repository.js";
import { AuthController } from "./auth.controller.js";
import { SessionRepository } from "./session.repository.js";
import { UserRepository } from "./user.repository.js";
import { SessionService } from "./session.service.js";
import { SessionGuard } from "./session.guard.js";



@Module({
    controllers: [AuthController],
    providers: [AuthService, SessionGuard, EmailCodeRepository, SessionRepository, UserRepository, SessionService],
    imports: [EmailModule, DbModule]
})
export class AuthModule {}
