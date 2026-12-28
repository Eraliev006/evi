function required(envName: string): string {
    const value = process.env[envName];
    if (!value) {
        throw new Error(`${envName} is not set`);
    }
    return value
}

const databaseUrl = required("DATABASE_URL");
if (!URL.canParse(databaseUrl) || !["postgres:", "postgresql:"].includes(new URL(databaseUrl).protocol)) {
    throw new Error("Invalid DATABASE_URL");
}
const smtpHost = required("SMTP_HOST")
const smtpUser = required("SMTP_USER")
const smtpFrom = required("SMTP_FROM")
const smtpPassword = required("SMTP_PASSWORD")
const smtpPort = Number(required("SMTP_PORT"))

if (!Number.isInteger(smtpPort) || smtpPort < 1 || smtpPort > 65535) {
    throw new Error("SMTP_PORT must be an integer between 1 and 65535");
}

export const config = {
    dbUrl: databaseUrl,
    smtpHost: smtpHost,
    smtpPort: smtpPort,
    smtpUser: smtpUser,
    smtpFrom: smtpFrom,
    smtpPassword: smtpPassword,
}