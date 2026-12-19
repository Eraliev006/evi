import { createZodDto } from "nestjs-zod";
import { SendMessageSchema } from "@ev/contracts";

export class MessageRequestDto extends createZodDto(SendMessageSchema) {}