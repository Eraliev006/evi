import {Module} from "@nestjs/common";
import {ChatModule} from "./modules/chat/chat.module.js";
import { ZodValidationPipe } from "nestjs-zod";
import { APP_PIPE } from "@nestjs/core";

@Module({
    imports: [ChatModule],
    providers: [
        {provide: APP_PIPE, useClass: ZodValidationPipe}
    ],
    controllers: [],
})
export class AppModule {}