import {z} from "zod";
import { ToolCallingSchema } from "./tool.js";

export const  MessageSchema = z.object({
    role: z.enum(["user", "assistant", "tool"]),
    toolName: z.string().optional(),
    content: z.string(),
    toolsCalled: z.array(ToolCallingSchema).optional(),
    toolCallId: z.string().optional(),
});

const ChatInputSchema = MessageSchema.pick({ role: true, content: true }).extend({
    role: z.enum(["user", "assistant"]),
}).strict();

export const SendMessageSchema = z.object({
    messages: z.array(ChatInputSchema).min(1),
    model: z.string().nonempty().optional()
});

export const IdempotencyKeySchema = z.uuid();


export type Message = z.infer<typeof MessageSchema>;
export type SendMessageRequest = z.infer<typeof SendMessageSchema>;
export const ChatMessagesResponseSchema = z.object({ messages: z.array(MessageSchema.extend({ id: z.uuid() })) });
export type ChatMessagesResponse = z.infer<typeof ChatMessagesResponseSchema>;
