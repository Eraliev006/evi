export type ToolDefinition = {
    name: string,
    description: string,
    parameters:  Record<string, unknown>
}

export type Tool = {
    definition: ToolDefinition,
    execute: (args: Record<string, unknown>) => Promise<string>
}