import {defineConfig} from "drizzle-kit";
import { loadEnvFile } from "process";

if (!process.env.DATABASE_URL) loadEnvFile();

const url = process.env.DATABASE_URL;
if (!url) {
    throw new Error("DATABASE_URL is not set");
}

export default defineConfig({
    out: "./drizzle",
    schema: "./src/db/schema/index.ts",
    dialect: "postgresql",
    dbCredentials: {
        url
    },
});
