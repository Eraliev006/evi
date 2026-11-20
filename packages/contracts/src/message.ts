
export type Message = {
    role: "user" | "assistant" | "tool";
    toolName?: string;
    content: string;
}
