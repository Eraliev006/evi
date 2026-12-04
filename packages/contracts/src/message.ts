import {z} from "zod";
import { ToolCallingSchema } from "./tool.js";

export const  MessageSchema = z.object({
    role: z.enum(["user", "assistant", "tool"]),
    toolName: z.string().optional(),
    content: z.string(),
    toolsCalled: z.array(ToolCallingSchema).optional(),
    toolCallId: z.string().optional(),
});

export type Message = z.infer<typeof MessageSchema>;
