import { Module } from "@nestjs/common";
import { APP_PIPE } from "@nestjs/core";
import { ZodValidationPipe } from "nestjs-zod";
import { DbModule } from "./db/db.module.js";
import { AuthModule } from "./modules/auth/auth.module.js";

@Module({
    imports: [DbModule, AuthModule],
    providers: [
        {provide: APP_PIPE, useClass: ZodValidationPipe}
    ]
})
export class AppModule {}