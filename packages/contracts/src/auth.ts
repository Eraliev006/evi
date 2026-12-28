
import {z} from 'zod';

export const RequestCodeSchema = z.object({
    email: z.email(),
})

export const ResponseCodeSchema = z.object({
    message: z.string(),
    retryAfter: z.number().nonnegative().int()
})

export const VerifyCodeRequestSchema = z.object({
    email: z.email(),
    code: z.string().regex(/^[0-9]{6}$/)
})

export const VerifyCodeResponseSchema = z.object({
    sessionToken: z.string().nonempty(),
    user: z.object({
        email: z.email(),
        id: z.uuid(),
    }),
    expiresAt: z.iso.datetime()
})

export const SessionResponseSchema = z.object({
    userId: z.uuid(),
    sessionId: z.uuid()
})

export type VerifyCodeResponse = z.infer<typeof VerifyCodeResponseSchema>
export type ResponseCode = z.infer<typeof ResponseCodeSchema>;
export type RequestCode = z.infer<typeof RequestCodeSchema>;
export type VerifyCodeRequest = z.infer<typeof VerifyCodeRequestSchema>
export type SessionResponse = z.infer<typeof SessionResponseSchema>