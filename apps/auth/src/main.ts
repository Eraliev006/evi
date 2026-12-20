import { NestFactory } from "@nestjs/core";
import { AppModule } from "./app.module.js";


const app = await NestFactory.create(AppModule);
app.enableShutdownHooks()
await app.listen(8081)
console.log("Server is running on port 8081")