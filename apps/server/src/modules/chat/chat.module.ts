import {Module} from "@nestjs/common";
import {ChatController} from "./chat.controller.js";
import {ChatService} from "./chat.service.js";
import { ModelModule } from "../model/model.module.js";
import { DbModule } from "../../db/db.module.js";
import { ChatRepository } from "./chat.repository.js";

@Module({
    controllers: [ChatController],
    providers: [ChatService, ChatRepository],
    imports: [ModelModule, DbModule]
})
export class ChatModule {}