import {z} from "zod";

export const  MessageSchema = z.object({
    role: z.enum(["user", "assistant", "tool"]),
    toolName: z.string().optional(),
    content: z.string(),
});

export type Message = z.infer<typeof MessageSchema>;
