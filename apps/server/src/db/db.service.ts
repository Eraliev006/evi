import { Injectable, Logger, type OnApplicationShutdown } from "@nestjs/common";
import { drizzle, type NodePgDatabase } from "drizzle-orm/node-postgres";
import { Pool } from "pg";
import { config } from "../config.js";
import { sql } from "drizzle-orm";


@Injectable()
export class DbService implements OnApplicationShutdown{
    private pool: Pool;
    private db: NodePgDatabase;

    constructor() {
        this.pool = new Pool({ connectionString: config.dbUrl, connectionTimeoutMillis: 3000 });
        this.pool.on("error", () => Logger.error("Idle database connection lost", "DbService"));
        this.db = drizzle({client: this.pool});
    }

    async onApplicationShutdown() {
        await this.pool.end();
    }
    getDb(): NodePgDatabase {
        return this.db
    }

    async checkConnection() {
        return this.db.execute(sql`SELECT 1 as ok`);
    }
}

type Database = ReturnType<DbService["getDb"]>;

export type DbTransaction =
    Parameters<Parameters<Database["transaction"]>[0]>[0];