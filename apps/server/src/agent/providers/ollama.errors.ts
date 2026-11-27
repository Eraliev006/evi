export class OllamaError extends Error {
    constructor(message: string, readonly status?: number, options?: ErrorOptions) {
        super(message, options);
    }
}