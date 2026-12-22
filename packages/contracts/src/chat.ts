import { z } from "zod";

export const CreateChatSchema = z.object({
    title: z.string().trim().min(1).max(255).optional(),
});

export const CreateChatResponseSchema = z.object({
    id: z.uuid(),
});

export const ChatSchema = z.object({
    id: z.uuid(),
    title: z.string().nonempty(),
    userId: z.uuid(),
    isPinned: z.boolean(),
    createdAt: z.iso.datetime(),
    updatedAt: z.iso.datetime(),
    archivedAt: z.iso.datetime().nullable(),
})


export const ResponseChatsSchema = z.object({
    chats: z.array(ChatSchema),
    pagination: z.object({
    page: z.number().int().positive().default(1),
    limit: z.number().int().positive().default(20),
    total: z.number().int().nonnegative(),
    }).optional()
})

export type Chat = z.infer<typeof ChatSchema>;
export type ResponseChats = z.infer<typeof ResponseChatsSchema>
export type CreateChatRequest = z.infer<typeof CreateChatSchema>;
export type CreateChatResponse = z.infer<typeof CreateChatResponseSchema>;
