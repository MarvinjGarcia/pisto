import { ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

export function mcpPublicUrl(config: ConfigService): string {
  const url = config.get<string>('MCP_PUBLIC_URL');
  if (!url || !url.startsWith('https://'))
    throw new ServiceUnavailableException('MCP is not configured');
  return url.replace(/\/$/, '');
}

export function mcpMetadata(config: ConfigService) {
  const supabase = config.get<string>('SUPABASE_URL');
  if (!supabase)
    throw new ServiceUnavailableException('OAuth is not configured');
  return {
    resource: mcpPublicUrl(config),
    authorization_servers: [`${supabase.replace(/\/$/, '')}/auth/v1`],
    bearer_methods_supported: ['header'],
  };
}

export function mcpChallenge(config: ConfigService): string {
  const resource = new URL(mcpPublicUrl(config));
  return `Bearer resource_metadata="${resource.origin}/.well-known/oauth-protected-resource${resource.pathname}"`;
}
