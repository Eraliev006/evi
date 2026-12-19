import {createZodDto} from "nestjs-zod";
import {CreateChatSchema} from "@ev/contracts";

export class ChatCreateDto extends createZodDto(CreateChatSchema) {}
