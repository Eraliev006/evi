import { BadRequestException, Body, Controller, Get, Header, Headers, Param, ParseUUIDPipe, Post, Req, UnauthorizedException, UseGuards } from "@nestjs/common";
import { MessageService } from "./message.service.js";
import { MessageRequestDto } from "./message.dto.js";
import { IdempotencyKeySchema } from "@ev/contracts";
import { SessionGuard } from "../auth/session.guard.js";

import type { ChatMessagesResponse, Message } from "@ev/contracts";
import type {SessionRequest} from "../auth/session.guard.js"

@Controller("c/:chatId/messages")
export class MessageController {
    constructor(private readonly messageService: MessageService) {}

    @Get()
    @Header("Cache-Control", "no-store")
    @UseGuards(SessionGuard)
    async getMessages(
        @Req() request: SessionRequest,
        @Param("chatId", ParseUUIDPipe) chatId: string,
    ): Promise<ChatMessagesResponse> {
        if (!request.auth) throw new UnauthorizedException();
        return this.messageService.getMessages(request.auth.userId, chatId);
    }

    @Post()
    @UseGuards(SessionGuard)
    async send(
        @Req() request: SessionRequest,
        @Param("chatId", ParseUUIDPipe) chatId: string,
        @Body() body: MessageRequestDto,
        @Headers('idempotency-key') idempotencyKey: string | undefined
    ): Promise<Message> {
        if (!request.auth) {
            throw new UnauthorizedException()
        }

        const parsedKey = IdempotencyKeySchema.safeParse(idempotencyKey);

        if (!parsedKey.success) {
            throw new BadRequestException("Idempotency-Key header must be a UUID")
        }
        return this.messageService.reply(
            body.messages,
            chatId,
            parsedKey.data,
            request.auth.userId,
            body.model,
        );
    }
}