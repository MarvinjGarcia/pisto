import {
  Body,
  Controller,
  Delete,
  Get,
  HttpException,
  Post,
  Req,
  Res,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { AuthService } from '../auth/auth.service.js';
import { McpService, tools } from './mcp.service.js';

interface RpcRequest {
  jsonrpc?: unknown;
  id?: unknown;
  method?: unknown;
  params?: unknown;
}
const isObject = (value: unknown): value is Record<string, unknown> =>
  value !== null && typeof value === 'object' && !Array.isArray(value);

@Controller('mcp')
export class McpController {
  constructor(
    private readonly config: ConfigService,
    private readonly auth: AuthService,
    private readonly mcp: McpService,
  ) {}

  private url() {
    const url = this.config.get<string>('MCP_PUBLIC_URL');
    if (!url || !url.startsWith('https://'))
      throw new ServiceUnavailableException('MCP is not configured');
    return url.replace(/\/$/, '');
  }

  @Get('oauth-protected-resource')
  metadata() {
    const supabase = this.config.get<string>('SUPABASE_URL');
    if (!supabase)
      throw new ServiceUnavailableException('OAuth is not configured');
    return {
      resource: this.url(),
      authorization_servers: [`${supabase.replace(/\/$/, '')}/auth/v1`],
      bearer_methods_supported: ['header'],
    };
  }

  private async authenticate(
    req: FastifyRequest,
    reply: FastifyReply,
  ): Promise<string | undefined> {
    const token = /^Bearer ([^\s]+)$/i.exec(
      req.headers.authorization ?? '',
    )?.[1];
    if (!token) {
      reply
        .header(
          'WWW-Authenticate',
          `Bearer resource_metadata="${this.url()}/oauth-protected-resource"`,
        )
        .code(401)
        .send({ error: 'Authentication required' });
      return;
    }
    let claims: Record<string, unknown>;
    try {
      const parts = token.split('.');
      if (parts.length !== 3) throw new Error('Invalid token');
      claims = JSON.parse(
        Buffer.from(parts[1], 'base64url').toString('utf8'),
      ) as Record<string, unknown>;
    } catch {
      reply.code(401).send({ error: 'Invalid OAuth token' });
      return;
    }
    const supabase = this.config
      .get<string>('SUPABASE_URL')
      ?.replace(/\/$/, '');
    if (
      !supabase ||
      typeof claims.client_id !== 'string' ||
      !claims.client_id ||
      claims.iss !== `${supabase}/auth/v1` ||
      claims.aud !== 'authenticated' ||
      claims.role !== 'authenticated'
    ) {
      reply.code(401).send({ error: 'OAuth token required' });
      return;
    }
    try {
      const user = await this.auth.verifyToken(token);
      if (claims.sub !== user.id || claims.user_id !== user.id)
        throw new Error('Identity mismatch');
      const owner = this.config.get<string>('MCP_OWNER_USER_ID');
      if (!owner || owner !== user.id) {
        reply.code(403).send({ error: 'MCP access denied' });
        return;
      }
      return user.id;
    } catch (error) {
      if (error instanceof HttpException && error.getStatus() === 503)
        throw error;
      reply.code(401).send({ error: 'Invalid OAuth token' });
      return;
    }
  }

  @Post()
  async post(
    @Req() req: FastifyRequest,
    @Res() reply: FastifyReply,
    @Body() body: RpcRequest,
  ) {
    // MCP clients call server-to-server. Reject browser origins to avoid a
    // cross-site page driving a connected user's financial tools.
    if (req.headers.origin) {
      reply.code(403).send({ error: 'Browser origin is not allowed' });
      return;
    }
    const userId = await this.authenticate(req, reply);
    if (!userId) return;
    if (
      !isObject(body) ||
      body.jsonrpc !== '2.0' ||
      typeof body.method !== 'string'
    ) {
      reply.code(400).send({
        jsonrpc: '2.0',
        id: null,
        error: { code: -32600, message: 'Invalid request' },
      });
      return;
    }
    if (
      body.method === 'notifications/initialized' ||
      body.method === 'notifications/cancelled'
    ) {
      reply.code(202).send();
      return;
    }
    if (typeof body.id !== 'string' && typeof body.id !== 'number') {
      reply.code(400).send({
        jsonrpc: '2.0',
        id: null,
        error: { code: -32600, message: 'Request id required' },
      });
      return;
    }
    const respond = (result: unknown) =>
      reply.send({ jsonrpc: '2.0', id: body.id, result });
    switch (body.method) {
      case 'initialize':
        respond({
          protocolVersion: '2025-06-18',
          capabilities: { tools: {} },
          serverInfo: { name: 'Pisto', version: '0.1.0' },
        });
        return;
      case 'ping':
        respond({});
        return;
      case 'tools/list':
        respond({ tools });
        return;
      case 'tools/call': {
        if (
          !isObject(body.params) ||
          typeof body.params.name !== 'string' ||
          (body.params.arguments !== undefined &&
            !isObject(body.params.arguments))
        ) {
          reply.send({
            jsonrpc: '2.0',
            id: body.id,
            error: { code: -32602, message: 'Invalid tool arguments' },
          });
          return;
        }
        try {
          const data = await this.mcp.call(
            userId,
            body.params.name,
            (body.params.arguments ?? {}) as Record<string, unknown>,
          );
          respond({ content: [{ type: 'text', text: JSON.stringify(data) }] });
        } catch (error) {
          const message =
            error instanceof HttpException && error.getStatus() < 500
              ? error.message
              : 'Unable to complete query';
          respond({
            content: [{ type: 'text', text: message }],
            isError: true,
          });
        }
        return;
      }
      default:
        reply.send({
          jsonrpc: '2.0',
          id: body.id,
          error: { code: -32601, message: 'Method not found' },
        });
    }
  }

  @Get()
  unsupportedGet(@Res() reply: FastifyReply) {
    reply.code(405).send();
  }

  @Delete()
  unsupportedDelete(@Res() reply: FastifyReply) {
    reply.code(405).send();
  }
}
