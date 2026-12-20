
import {z} from 'zod';

export const RequestCodeSchema = z.object({
    email: z.email().nonempty(),
})

export const ResponseCodeSchema = z.object({
    message: z.string(),
    retryAfter: z.number().nonnegative().int()
})

export const VerifyCodeRequestSchema = z.object({
    email: z.email().nonempty(),
    code: z.string().regex(/^[0-9]{6}$/).length(6).nonempty()
})

export type ResponseCode = z.infer<typeof ResponseCodeSchema>;
export type RequestCode = z.infer<typeof RequestCodeSchema>;
export type VerifyCodeRequest = z.infer<typeof VerifyCodeRequestSchema>