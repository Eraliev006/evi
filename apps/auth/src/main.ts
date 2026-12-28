import { NestFactory } from "@nestjs/core";
import { AppModule } from "./app.module.js";
import { setupOpenApi } from "./openapi.js";
import { DbService } from "./db/db.service.js";

const app = await NestFactory.create(AppModule);
app.enableShutdownHooks();
const production = process.env.NODE_ENV === "production";
if (production) await app.get(DbService).checkConnection();
else setupOpenApi(app);
const host = production ? "127.0.0.1" : "0.0.0.0";
await app.listen(8081, host);
console.log("Server is running on port 8081");
