import { Module } from "@nestjs/common";
import { AuthClientService } from "./auth-client.service.js";
import { SessionGuard } from "./session.guard.js";


@Module({
    providers: [AuthClientService, SessionGuard],
    exports: [AuthClientService, SessionGuard]
})
export class AuthModule {}