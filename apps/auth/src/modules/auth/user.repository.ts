import { Injectable } from "@nestjs/common";
import { DbService } from "../../db/db.service.js";
import { users } from "../../db/schema/index.js";

import type {User} from "../../db/schema/index.js";
import { eq } from "drizzle-orm";
@Injectable()
export class UserRepository {
    private readonly db: ReturnType<DbService["getDb"]>;

    constructor(dbService: DbService) {
        this.db = dbService.getDb();
    }

    async findOrCreateByEmail(email: string): Promise<User> {
        const created = await this.db.insert(users)
            .values({email: email})
            .onConflictDoNothing({
                target: users.email,
            }).returning()

        const insertedUser = created.at(0);

        if (insertedUser) {
            return insertedUser;
        }

        const rows = await this.db.select()
            .from(users)
            .where(eq(users.email, email));
        const existingUser = rows.at(0);

        if (!existingUser) {
            throw new Error("User not found after insert conflict");
        }

        return existingUser;
    }
}
