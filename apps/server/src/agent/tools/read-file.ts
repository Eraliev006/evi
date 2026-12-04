import {readFile} from "node:fs/promises";
import path from "node:path";
import {config} from "../../config.js";
import type {Tool} from "./tools.js"

function checkIsRelativeToWorkspace(fullPath:string): boolean {
    return fullPath.startsWith(config.workspacePath + path.sep)
}

export const readFileTool: Tool = {
    definition: {
        name: "read_file",
        description: "Read a text file from the workspace. Path is relative to the workspace root.",
        parameters: {
            type: "object",
            properties: {
                path: {type: "string", description: "File path relative to the workspace, e.g. notes.md"}
            },
            required: ['path']
        }
    },
    execute: async (args) => {
        const filePath = args.path;
        if (typeof filePath !== "string") 
            return "Path should be string"

        const fullPath = path.resolve(config.workspacePath, filePath)

        if (!checkIsRelativeToWorkspace(fullPath)) {
            return `Error: access denied, path is outside the workspace: ${filePath}`;
        }
        try {
            return await readFile(fullPath, "utf-8");
        } catch {
            return "Can't read the file"
        }
    }
}