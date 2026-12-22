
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

export const VerifyCodeResponseSchema = z.object({
    sessionToken: z.string().nonempty(),
    user: z.object({
        email: z.email().nonempty(),
        id: z.uuid().nonempty(),
    }),
    expiresAt: z.iso.datetime()
})

export const SessionResponseSchema = z.object({
    userId: z.uuid().nonempty(),
    sessionId: z.uuid().nonempty()
})

export type VerifyCodeResponse = z.infer<typeof VerifyCodeResponseSchema>
export type ResponseCode = z.infer<typeof ResponseCodeSchema>;
export type RequestCode = z.infer<typeof RequestCodeSchema>;
export type VerifyCodeRequest = z.infer<typeof VerifyCodeRequestSchema>
export type SessionResponse = z.infer<typeof SessionResponseSchema>