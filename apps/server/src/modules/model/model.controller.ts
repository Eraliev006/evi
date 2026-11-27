import type { ModelResponse } from "@ev/contracts";
import { Controller, Get } from "@nestjs/common";
import { ModelService } from "./model.service.js";


@Controller("models")
export class ModelController {
    constructor (private readonly modelService: ModelService) {}

    @Get()
    async getModels(): Promise<ModelResponse> {
        return this.modelService.getModels();
    }
}