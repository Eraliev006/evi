import {Module} from "@nestjs/common";
import {ChatModule} from "./modules/chat/chat.module.js";
import { ZodValidationPipe } from "nestjs-zod";
import { APP_PIPE } from "@nestjs/core";
import { ModelModule } from "./modules/model/model.module.js";
import { MessageModule } from "./modules/message/message.module.js";

@Module({
    imports: [ChatModule, ModelModule, MessageModule],
    providers: [
        {provide: APP_PIPE, useClass: ZodValidationPipe}
    ],
    controllers: [],
})
export class AppModule {}