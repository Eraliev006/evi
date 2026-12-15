import {createZodDto} from "nestjs-zod";
import {ChatRequestSchema, CreateChatSchema} from "@ev/contracts";

export class ChatCreateDto extends createZodDto(CreateChatSchema) {}
export class ChatRequestDto extends createZodDto(ChatRequestSchema) {}