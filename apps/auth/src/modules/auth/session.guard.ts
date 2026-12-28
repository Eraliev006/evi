import { CanActivate, ExecutionContext, Injectable, UnauthorizedException } from "@nestjs/common";
import { SessionService } from "./session.service.js";

import type { Request } from "express";
import type { SessionContext } from "./session.service.js";

export type SessionRequest = Request & {
    auth?: SessionContext;
};

@Injectable()
export class SessionGuard implements CanActivate {
    constructor(
        private readonly sessionService: SessionService,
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
        request.auth = await this.sessionService.validateSession(token);
        return true;
    }  
}