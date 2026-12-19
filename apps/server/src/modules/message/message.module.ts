import { Module } from "@nestjs/common";
import { MessageService } from "./message.service.js";
import { ModelModule } from "../model/model.module.js";
import { MessageController } from "./message.controller.js";
import { ChatModule } from "../chat/chat.module.js";
import { DbModule } from "../../db/db.module.js";
import { MessageRepository } from "./message.repository.js";
import { SendRequestRepository } from "./send-request.repository.js";


@Module(
    {
        controllers: [MessageController],
        providers: [MessageService, MessageRepository, SendRequestRepository],
        imports: [ModelModule, ChatModule, DbModule],
        exports: [MessageService]
    }
)
export class MessageModule {}