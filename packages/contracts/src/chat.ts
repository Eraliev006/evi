import {z} from "zod";
import {MessageSchema} from "./message.js";

export const ChatRequestSchema = z.object({
    messages: z.array(MessageSchema).min(1),
});

export type ChatRequest = z.infer<typeof ChatRequestSchema>;