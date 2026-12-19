import { z } from "zod";

export const CreateChatSchema = z.object({
    title: z.string().trim().min(1).max(255).optional(),
});

export type CreateChatRequest = z.infer<typeof CreateChatSchema>;