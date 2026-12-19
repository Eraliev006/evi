import { BadRequestException, Body, Controller, Headers, Param, ParseUUIDPipe, Post } from "@nestjs/common";
import { MessageService } from "./message.service.js";
import { MessageRequestDto } from "./message.dto.js";
import { IdempotencyKeySchema } from "@ev/contracts";


@Controller("c/:chatId/messages")
export class MessageController {
    constructor(private readonly messageService: MessageService) {}

    @Post()
    async send(
        @Param("chatId", ParseUUIDPipe) chatId: string,
        @Body() body: MessageRequestDto,
        @Headers('idempotency-key') idempotencyKey: string | undefined
    ) {
        const parsedKey = IdempotencyKeySchema.safeParse(idempotencyKey);

        if (!parsedKey.success) {
            throw new BadRequestException("Idempotency-Key header must be a UUID")
        }
        return this.messageService.reply(
            body.messages,
            chatId,
            parsedKey.data,
            body.model
        );
    }
}