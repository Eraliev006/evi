import { Catch, Logger, Module, type ArgumentsHost, type ExceptionFilter } from "@nestjs/common";
import { APP_FILTER } from "@nestjs/core";
import { DrizzleQueryError } from "drizzle-orm";
import type { Response } from "express";
import { DbService } from "./db.service.js";

// Drizzle includes bound parameters in its exception message.
@Catch(DrizzleQueryError)
class QueryErrorFilter implements ExceptionFilter {
    catch(_error: DrizzleQueryError, host: ArgumentsHost) {
        Logger.error("Database query failed", "DbModule");
        host.switchToHttp().getResponse<Response>().status(500).json({
            statusCode: 500,
            message: "Internal server error",
        });
    }
}

@Module({
    providers: [DbService, { provide: APP_FILTER, useClass: QueryErrorFilter }],
    exports: [DbService],
})
export class DbModule {}
