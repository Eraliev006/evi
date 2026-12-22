import { RequestCodeSchema, ResponseCodeSchema, SessionResponseSchema, VerifyCodeRequestSchema, VerifyCodeResponseSchema } from "@ev/contracts";
import { createZodDto } from "nestjs-zod";


export class ResponseCodeDto extends createZodDto(ResponseCodeSchema) {}
export class RequestCodeDto extends createZodDto(RequestCodeSchema) {}

export class VerifyCodeRequestDto extends createZodDto(VerifyCodeRequestSchema) {}
export class VerifyCodeResponseDto extends createZodDto(VerifyCodeResponseSchema) {}

export class SessionResponseDto extends createZodDto(SessionResponseSchema) {}