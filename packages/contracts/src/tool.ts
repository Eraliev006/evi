import {z} from "zod";

export const ToolCallingSchema = z.object({
    id: z.string(),
    name: z.string(),
    arguments: z.record(z.string(), z.unknown()),
})

export type ToolCalling = z.infer<typeof ToolCallingSchema>