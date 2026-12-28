import { z } from "zod";

export const CapabilitySchema = z.enum(["tools", "thinking"])

export const ModelSchema = z.object({
    id: z.string(),
    name: z.string(),
    capabilities: z.array(CapabilitySchema),
    contextLength: z.int().positive().nullable()
})

export const ModelResponseSchema = z.object({
    models: z.array(ModelSchema),
    defaultModel: z.string()
});

export type Model = z.infer<typeof ModelSchema>;
export type ModelResponse = z.infer<typeof ModelResponseSchema>
export type Capability = z.infer<typeof CapabilitySchema>

