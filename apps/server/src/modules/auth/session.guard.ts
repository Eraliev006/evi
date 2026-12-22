import { Injectable, UnauthorizedException } from "@nestjs/common";
import type { CanActivate, ExecutionContext } from "@nestjs/common";
import { AuthClientService } from "./auth-client.service.js";
import type { SessionResponse } from "@ev/contracts";
import type { Request } from "express";

export type SessionRequest = Request & {
    auth?: SessionResponse;
};

@Injectable()
export class SessionGuard implements CanActivate {
    constructor(
        private readonly authClientService: AuthClientService,
    ) {}

    async canActivate(context: ExecutionContext): Promise<boolean> {
        const request = context.switchToHttp().getRequest<SessionRequest>();
        const authorization = request.headers.authorization;

        if (!authorization) {
            throw new UnauthorizedException();
        }   

        const [scheme, token, ...extra] = authorization.split(" ");        
        if (scheme?.toLowerCase() !== "bearer" || !token || extra.length > 0) {
            throw new UnauthorizedException();
        }
        request.auth = await this.authClientService.validateSession(token);
        return true;
    }  
}