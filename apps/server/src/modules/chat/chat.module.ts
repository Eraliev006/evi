import {Module} from "@nestjs/common";
import {ChatController} from "./chat.controller.js";
import {ChatService} from "./chat.service.js";
import { ModelModule } from "../model/model.module.js";

@Module({
    controllers: [ChatController],
    providers: [ChatService],
    imports: [ModelModule]
})
export class ChatModule {}