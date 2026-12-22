import type { INestApplication } from "@nestjs/common";
import { DocumentBuilder, SwaggerModule } from "@nestjs/swagger";
import { cleanupOpenApiDoc } from "nestjs-zod";

export function setupOpenApi(app: INestApplication): void {
    const config = new DocumentBuilder()
        .setTitle("Evi Auth API")
        .setDescription("Email-code sign-in for native clients. Requesting a code sends a real email; verifying it consumes the code and creates a session.")
        .setVersion("0.1")
        .addBearerAuth({
            type: "http",
            scheme: "bearer",
            bearerFormat: "opaque",
            description: "Opaque session token returned by POST /auth/verify-code. Enter the token without the Bearer prefix.",
        }, "session")
        .build();

    const document = cleanupOpenApiDoc(SwaggerModule.createDocument(app, config));
    SwaggerModule.setup("docs", app, document, {
        jsonDocumentUrl: "docs-json",
        swaggerOptions: { persistAuthorization: false },
    });
}
