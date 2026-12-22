import {Module} from "@nestjs/common";
import {ChatController} from "./chat.controller.js";
import {ChatService} from "./chat.service.js";
import { DbModule } from "../../db/db.module.js";
import { ChatRepository } from "./chat.repository.js";
import { AuthModule } from "../auth/auth.module.js";

@Module({
    controllers: [ChatController],
    providers: [ChatService, ChatRepository],
    imports: [DbModule, AuthModule],
    exports: [ChatService]
})
export class ChatModule {}