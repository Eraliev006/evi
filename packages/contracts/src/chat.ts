import { z } from "zod";
import { MessageSchema } from "./message.js";

export const ChatRequestSchema = z.object({
    chatId: z.uuid().optional(),
    messages: z.array(MessageSchema).min(1),
    model: z.string().nonempty().optional()
});

export type ChatRequest = z.infer<typeof ChatRequestSchema>;

export const CreateChatSchema = z.object({
    title: z.string().trim().min(1).max(255).optional(),
});

export type CreateChatRequest = z.infer<typeof CreateChatSchema>;