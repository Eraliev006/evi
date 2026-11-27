import {Injectable, ServiceUnavailableException} from "@nestjs/common";
import type {ModelResponse} from "@ev/contracts";
import { getModels } from "../../agent/providers/ollama.js";
import { config } from "../../config.js";
import { OllamaError } from "../../agent/providers/ollama.errors.js";


@Injectable()
export class ModelService {
    async getModels(): Promise<ModelResponse> {
        
        try{
            const models = await getModels();
            return {
                models,
                defaultModel: config.ollamaModel
            }
        }
        catch (error) {
            if (error instanceof OllamaError) {
                throw new ServiceUnavailableException(error.message);
            }
            throw error;
        }
    }
}   