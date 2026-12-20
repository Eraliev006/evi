import { RequestCodeSchema, ResponseCodeSchema } from "@ev/contracts";
import { createZodDto } from "nestjs-zod";


export class ResponseCodeDto extends createZodDto(ResponseCodeSchema) {}
export class RequestCodeDto extends createZodDto(RequestCodeSchema) {}