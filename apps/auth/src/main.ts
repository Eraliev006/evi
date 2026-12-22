import { NestFactory } from "@nestjs/core";
import { AppModule } from "./app.module.js";
import { setupOpenApi } from "./openapi.js";


const app = await NestFactory.create(AppModule);
app.enableShutdownHooks()
setupOpenApi(app);
await app.listen(8081)
console.log("Server is running on port 8081")
