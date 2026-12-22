import { Body, Controller, Get, Header, HttpCode, HttpStatus, Post, Req, UnauthorizedException, UseGuards } from "@nestjs/common";
import { AuthService } from "./auth.service.js";
import { RequestCodeDto, ResponseCodeDto, SessionResponseDto, VerifyCodeRequestDto, VerifyCodeResponseDto } from "./auth.dto.js";
import { ApiAcceptedResponse, ApiBadRequestResponse, ApiBearerAuth, ApiInternalServerErrorResponse, ApiNoContentResponse, ApiOkResponse, ApiOperation, ApiServiceUnavailableResponse, ApiTags, ApiTooManyRequestsResponse, ApiUnauthorizedResponse } from "@nestjs/swagger";
import { SessionGuard } from "./session.guard.js";

import type {SessionRequest} from './session.guard.js'
import { SessionService } from "./session.service.js";
import type { ResponseCode, SessionResponse, VerifyCodeResponse } from "@ev/contracts";


@ApiTags("Auth")
@Controller("auth")
export class AuthController {
    constructor(private readonly authService: AuthService, private readonly sessionService: SessionService) {}

    @Post('request-code')
    @HttpCode(HttpStatus.ACCEPTED)
    @ApiOperation({ summary: "Request an email code", description: "Sends a real email. Codes expire after five minutes; resend is allowed after 60 seconds." })
    @ApiAcceptedResponse({ type: ResponseCodeDto.Output, description: "Code request accepted." })
    @ApiBadRequestResponse({ description: "The email is missing or invalid." })
    @ApiTooManyRequestsResponse({ description: "Resend cooldown is active. The response includes retryAfter in seconds." })
    @ApiServiceUnavailableResponse({ description: "Email delivery failed. The saved code and cooldown are retained." })
    @ApiInternalServerErrorResponse({ description: "An unexpected persistence error occurred." })
    async requestCode(
        @Body() body: RequestCodeDto
    ): Promise<ResponseCode> {
        return this.authService.requestCode(body.email)
    }

    @Post('verify-code')
    @HttpCode(HttpStatus.OK)
    @Header("Cache-Control", "no-store")
    @ApiOperation({ summary: "Verify an email code and sign in", description: "Consumes the OTP and creates a session atomically. The returned secret is for native clients; this endpoint does not set a browser session cookie." })
    @ApiOkResponse({
        type: VerifyCodeResponseDto.Output,
        description: "Signed in. Store the secret securely; do not log the response.",
        headers: {
            "Cache-Control": {
                description: "Prevents storage of the response containing the session secret.",
                schema: { type: "string", example: "no-store" },
            },
        },
    })
    @ApiBadRequestResponse({ description: "Email or six-digit code has an invalid format." })
    @ApiUnauthorizedResponse({ description: "Invalid, expired, used, or concurrently replaced code." })
    @ApiTooManyRequestsResponse({ description: "Five failed attempts exhausted the current code. Request a new code." })
    @ApiInternalServerErrorResponse({ description: "Login failed. Changes inside the login transaction are rolled back." })
    async verify_code(
        @Body() codeRequest: VerifyCodeRequestDto
    ): Promise<VerifyCodeResponse> {
        return this.authService.verifyCode(codeRequest.code, codeRequest.email)
    }

    @Post('logout')
    @HttpCode(HttpStatus.NO_CONTENT)
    @UseGuards(SessionGuard)
    @ApiBearerAuth("session")
    @ApiOperation({ summary: "Sign out of the current session", description: "Revokes only the session identified by the Bearer token. Other sessions remain valid. After success, the client should remove its local token." })
    @ApiNoContentResponse({ description: "Current session revoked. No response body." })
    @ApiUnauthorizedResponse({ description: "Missing or malformed Bearer token, or an invalid, expired or revoked session." })
    @ApiInternalServerErrorResponse({ description: "Session storage could not complete the request." })
    async logout(
        @Req() request: SessionRequest
    ): Promise<void> {
        if (!request.auth) {
            throw new UnauthorizedException()
        }
        await this.sessionService.logout(request.auth)
    }

    @Get('session')
    @UseGuards(SessionGuard)
    @Header("Cache-Control", "no-store")
    @ApiBearerAuth("session")
    @ApiOkResponse({ type: SessionResponseDto.Output })
    @ApiUnauthorizedResponse({ description: "Invalid or missing session token." })
    async getSession(
        @Req() request: SessionRequest
    ): Promise<SessionResponse> {
        if (!request.auth) {
            throw new UnauthorizedException()
        }

        return request.auth;
    }

}
