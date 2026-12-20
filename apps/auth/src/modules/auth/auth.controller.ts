import { Body, Controller, HttpCode, HttpStatus, Post } from "@nestjs/common";
import { AuthService } from "./auth.service.js";
import { RequestCodeDto } from "./auth.dto.js";


@Controller("auth")
export class AuthController {
    constructor(private readonly authService: AuthService) {}

    @Post('request-code')
    @HttpCode(HttpStatus.ACCEPTED)
    async requestCode(
        @Body() body: RequestCodeDto
    ) {
        return await this.authService.requestCode(body.email)
    }
}