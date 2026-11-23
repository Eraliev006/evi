import {createZodDto} from "nestjs-zod";
import {ChatRequestSchema} from "@ev/contracts";

export class ChatRequestDto extends createZodDto(ChatRequestSchema) {}