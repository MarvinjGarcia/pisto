import {
  Body,
  Controller,
  Delete,
  Get,
  HttpException,
  Logger,
  Post,
  Req,
  Res,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { AuthService } from '../auth/auth.service.js';
import { McpService, tools } from './mcp.service.js';
import { mcpChallenge, mcpMetadata } from './mcp.metadata.js';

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
  private readonly logger = new Logger(McpController.name);

  constructor(
    private readonly config: ConfigService,
    private readonly auth: AuthService,
    private readonly mcp: McpService,
  ) {}

  @Get('oauth-protected-resource')
  metadata() {
    return mcpMetadata(this.config);
  }

  private unauthorized(reply: FastifyReply, message: string) {
    reply
      .header('WWW-Authenticate', mcpChallenge(this.config))
      .code(401)
      .send({ error: message });
  }

  private async authenticate(
    req: FastifyRequest,
    reply: FastifyReply,
  ): Promise<string | undefined> {
    const token = /^Bearer ([^\s]+)$/i.exec(
      req.headers.authorization ?? '',
    )?.[1];
    if (!token) {
      this.unauthorized(reply, 'Authentication required');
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
      this.unauthorized(reply, 'Invalid OAuth token');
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
      this.logger.warn('MCP OAuth token rejected: invalid claims');
      this.unauthorized(reply, 'OAuth token required');
      return;
    }
    try {
      const user = await this.auth.verifyToken(token);
      // Supabase identifies the user with `sub`. Its OAuth access tokens do
      // not necessarily contain a separate `user_id` claim.
      if (claims.sub !== user.id) throw new Error('Identity mismatch');
      const owner = this.config.get<string>('MCP_OWNER_USER_ID');
      if (!owner || owner !== user.id) {
        reply.code(403).send({ error: 'MCP access denied' });
        return;
      }
      return user.id;
    } catch (error) {
      if (error instanceof HttpException && error.getStatus() === 503)
        throw error;
      this.logger.warn(
        `MCP OAuth token rejected: ${error instanceof HttpException ? `verification ${error.getStatus()}` : 'identity mismatch'}`,
      );
      this.unauthorized(reply, 'Invalid OAuth token');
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
        if (!req.headers.authorization) {
          respond({
            content: [
              { type: 'text', text: 'Connect Pisto to use this tool.' },
            ],
            _meta: {
              'mcp/www_authenticate': [
                `${mcpChallenge(this.config)}, error="insufficient_scope", error_description="Connect Pisto to use this tool"`,
              ],
            },
            isError: true,
          });
          return;
        }
        const userId = await this.authenticate(req, reply);
        if (!userId) return;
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
  async get(@Req() req: FastifyRequest, @Res() reply: FastifyReply) {
    const userId = await this.authenticate(req, reply);
    if (userId) reply.code(405).send();
  }

  @Delete()
  unsupportedDelete(@Res() reply: FastifyReply) {
    reply.code(405).send();
  }
}
