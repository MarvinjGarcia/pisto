import { ConfigService } from '@nestjs/config';
import { McpController } from './mcp.controller.js';
import { McpDiscoveryController } from './mcp.discovery.controller.js';

const owner = '00000000-0000-0000-0000-000000000001';
const config = new ConfigService({
  SUPABASE_URL: 'https://example.supabase.co',
  MCP_PUBLIC_URL: 'https://api.example.com/api/v1/mcp',
  MCP_OWNER_USER_ID: owner,
});
const auth = { verifyToken: vi.fn().mockResolvedValue({ id: owner }) };
const mcp = { call: vi.fn() };
const controller = new McpController(config, auth as never, mcp as never);
const discovery = new McpDiscoveryController(config);

function token(claims: Record<string, unknown>) {
  return `eyJhbGciOiJub25lIn0.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.signature`;
}
function reply() {
  const result = {
    status: 200,
    body: undefined as unknown,
    headers: {} as Record<string, string>,
  };
  const handler = {
    code(value: number) {
      result.status = value;
      return handler;
    },
    header(key: string, value: string) {
      result.headers[key] = value;
      return handler;
    },
    send(value?: unknown) {
      result.body = value;
      return handler;
    },
  };
  return { handler: handler as never, result };
}

describe('McpController', () => {
  beforeEach(() => vi.clearAllMocks());

  it('advertises Supabase OAuth without exposing financial data', () => {
    expect(controller.metadata()).toEqual({
      resource: 'https://api.example.com/api/v1/mcp',
      authorization_servers: ['https://example.supabase.co/auth/v1'],
      bearer_methods_supported: ['header'],
    });
  });

  it('publishes the same metadata at standard discovery paths', () => {
    expect(discovery.metadata()).toEqual(controller.metadata());
    expect(discovery.metadataForResourcePath()).toEqual(controller.metadata());
  });

  it('challenges an initial GET request at the MCP URL', async () => {
    const response = reply();
    await controller.get({ headers: {} } as never, response.handler);
    expect(response.result.status).toBe(401);
    expect(response.result.headers['WWW-Authenticate']).toBe(
      'Bearer resource_metadata="https://api.example.com/.well-known/oauth-protected-resource/api/v1/mcp"',
    );
  });

  it('lets unauthenticated clients discover protected tools', async () => {
    const response = reply();
    await controller.post({ headers: {} } as never, response.handler, {
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/list',
    });
    expect(response.result.status).toBe(200);
    expect(response.result.body).toMatchObject({
      result: {
        tools: expect.arrayContaining([
          expect.objectContaining({
            name: 'get_balances',
            _meta: { securitySchemes: [{ type: 'oauth2', scopes: [] }] },
          }),
        ]),
      },
    });
    expect(auth.verifyToken).not.toHaveBeenCalled();
  });

  it('requests OAuth for a tool call without exposing financial data', async () => {
    const response = reply();
    await controller.post({ headers: {} } as never, response.handler, {
      jsonrpc: '2.0',
      id: 2,
      method: 'tools/call',
      params: { name: 'get_balances' },
    });
    expect(response.result.body).toMatchObject({
      result: {
        isError: true,
        _meta: {
          'mcp/www_authenticate': [
            expect.stringContaining('oauth-protected-resource'),
          ],
        },
      },
    });
    expect(mcp.call).not.toHaveBeenCalled();
  });

  it('rejects ordinary app sessions without OAuth client_id', async () => {
    const response = reply();
    const jwt = token({
      sub: owner,
      user_id: owner,
      iss: 'https://example.supabase.co/auth/v1',
      aud: 'authenticated',
      role: 'authenticated',
    });
    await controller.post(
      { headers: { authorization: `Bearer ${jwt}` } } as never,
      response.handler,
      {
        jsonrpc: '2.0',
        id: 3,
        method: 'tools/call',
        params: { name: 'list_workspaces' },
      },
    );
    expect(response.result.status).toBe(401);
    expect(auth.verifyToken).not.toHaveBeenCalled();
  });

  it('serves tools only after verification of the OAuth user', async () => {
    const response = reply();
    mcp.call.mockResolvedValueOnce({ workspaces: [] });
    const jwt = token({
      sub: owner,
      client_id: 'client',
      iss: 'https://example.supabase.co/auth/v1',
      aud: 'authenticated',
      role: 'authenticated',
    });
    await controller.post(
      { headers: { authorization: `Bearer ${jwt}` } } as never,
      response.handler,
      {
        jsonrpc: '2.0',
        id: 1,
        method: 'tools/call',
        params: { name: 'list_workspaces' },
      },
    );
    expect(response.result.status).toBe(200);
    expect(response.result.body).toMatchObject({
      result: {
        content: [{ type: 'text', text: '{"workspaces":[]}' }],
      },
    });
    expect(auth.verifyToken).toHaveBeenCalledWith(jwt);
    expect(mcp.call).toHaveBeenCalledWith(owner, 'list_workspaces', {});
  });

  it('rejects an OAuth token whose subject differs from the verified user', async () => {
    const response = reply();
    const jwt = token({
      sub: '00000000-0000-0000-0000-000000000002',
      client_id: 'client',
      iss: 'https://example.supabase.co/auth/v1',
      aud: 'authenticated',
      role: 'authenticated',
    });
    await controller.post(
      { headers: { authorization: `Bearer ${jwt}` } } as never,
      response.handler,
      {
        jsonrpc: '2.0',
        id: 4,
        method: 'tools/call',
        params: { name: 'list_workspaces' },
      },
    );
    expect(response.result.status).toBe(401);
    expect(mcp.call).not.toHaveBeenCalled();
  });
});
