import { SessionResponseSchema } from "@ev/contracts";
import type { SessionResponse } from "@ev/contracts";
import { Injectable, ServiceUnavailableException, UnauthorizedException } from "@nestjs/common";
import { config } from "../../config.js";


@Injectable()
export class AuthClientService {
    async validateSession(token: string): Promise<SessionResponse>{
        let response: Response;
        try {
            response = await fetch(
                new URL("/auth/session", config.authUrl),
                {
                    method: "GET",
                    headers: {
                        Authorization: `Bearer ${token}`,
                    },
                    signal: AbortSignal.timeout(3_000),
                    redirect: "error",
                },
            );
        } catch {
            throw new ServiceUnavailableException("Auth service unavailable");
        }
        if (response.status === 401) {
            throw new UnauthorizedException();
        }

        if (response.status !== 200) {
            throw new ServiceUnavailableException("Auth service unavailable");
        }
        try {
            const body: unknown = await response.json();
            return SessionResponseSchema.parse(body);
        } catch {
            throw new ServiceUnavailableException("Invalid Auth service response");
        }
    }
}