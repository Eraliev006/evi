import {Injectable} from "@nestjs/common";
import type {Message} from "@ev/contracts";
import {chat} from "../../agent/providers/ollama.js";

@Injectable()
export class ChatService {
    async reply(messages: Message[]): Promise<Message> {
        return await chat(messages);
    }
}   