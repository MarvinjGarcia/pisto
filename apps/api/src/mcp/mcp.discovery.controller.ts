import { Controller, Get } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { mcpMetadata } from './mcp.metadata.js';

@Controller('.well-known/oauth-protected-resource')
export class McpDiscoveryController {
  constructor(private readonly config: ConfigService) {}

  @Get()
  metadata() {
    return mcpMetadata(this.config);
  }

  @Get('api/v1/mcp')
  metadataForResourcePath() {
    return mcpMetadata(this.config);
  }
}
