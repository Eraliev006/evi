import {Body, Controller, Get, Post, Req, UnauthorizedException, UseGuards} from "@nestjs/common";
import {ChatCreateDto} from "./chat.dto.js";
import {ChatService} from "./chat.service.js";
import { SessionGuard } from "../auth/session.guard.js";

import type {SessionRequest} from "../auth/session.guard.js"
import type { CreateChatResponse, ResponseChats } from "@ev/contracts";

@Controller("c")
export class ChatController {
    constructor(
        private readonly chatService: ChatService,
    ) {}

    @Post()
    @UseGuards(SessionGuard)
    async create(
        @Body() body: ChatCreateDto,
        @Req() request: SessionRequest,
    ): Promise<CreateChatResponse> {
        if (!request.auth) {
            throw new UnauthorizedException()
        }
        return this.chatService.createChat(request.auth.userId, body.title);
    }
    @Get()
    @UseGuards(SessionGuard)
    async getChats(
        @Req() requests: SessionRequest
    ): Promise<ResponseChats> {
        if (!requests.auth) {
            throw new UnauthorizedException()
        }
        return this.chatService.getChats(requests.auth.userId);
    }
}