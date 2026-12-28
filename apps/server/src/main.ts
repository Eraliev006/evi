import { NestFactory } from "@nestjs/core";
import { AppModule } from "./app.module.js";
import { config } from "./config.js";
import { DbService } from "./db/db.service.js";

const app = await NestFactory.create(AppModule);
app.enableShutdownHooks();
const production = process.env.NODE_ENV === "production";
if (production) await app.get(DbService).checkConnection();
const host = production ? "127.0.0.1" : "0.0.0.0";
await app.listen(config.port, host);
console.log(`Server is running on port ${config.port}`);
