import {Body, Controller, Post} from "@nestjs/common";
import type {Message} from "@ev/contracts";
import {ChatRequestDto} from "./chat.dto.js";
import {ChatService} from "./chat.service.js";

@Controller("chat")
export class ChatController {
    constructor(private readonly chatService: ChatService) {}

    @Post()
    async create(@Body() body: ChatRequestDto): Promise<Message> {
        return this.chatService.reply(body.messages, body.model);
    }
}