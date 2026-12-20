import { Injectable } from "@nestjs/common";
import { config } from "../../config.js";
import { renderLoginCodeEmail } from "./templates/login-code.js";
import nodemailer from "nodemailer";


@Injectable()
export class EmailService {
    private readonly transporter: ReturnType<typeof nodemailer.createTransport>;

    constructor() {
        this.transporter = nodemailer.createTransport({
            host: config.smtpHost,
            port: config.smtpPort,
            secure: true,
            auth: {
                user: config.smtpUser,
                pass: config.smtpPassword
            }
        })
    }

    async sendLoginCode(email: string, code: string): Promise<void> {
        const { html, text } = renderLoginCodeEmail(code);

        await this.transporter.sendMail({
            from: config.smtpFrom,
            to: email,
            subject: "Your Evi sign-in code",
            html,
            text,
        });
    }
}