import {Body, Controller, Post} from "@nestjs/common";
import {ChatCreateDto} from "./chat.dto.js";
import {ChatService} from "./chat.service.js";

@Controller("c")
export class ChatController {
    constructor(
        private readonly chatService: ChatService,
    ) {}

    @Post()
    async create(@Body() body: ChatCreateDto) {
        const userId = "dbac062a-2fa4-426d-ac70-66115ef621a2";
        const id = await this.chatService.createChat(userId, body.title);
        return { id };
    }
}