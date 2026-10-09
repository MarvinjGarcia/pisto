import { ConfigService } from '@nestjs/config';
import { AuthService } from './auth.service.js';

describe('AuthService', () => {
  const id = '00000000-0000-0000-0000-000000000001';
  const service = new AuthService(
    new ConfigService({
      SUPABASE_URL: 'https://example.supabase.co',
      SUPABASE_PUBLISHABLE_KEY: 'public-test-key',
    }),
  );
  afterEach(() => vi.unstubAllGlobals());

  it('verifies the token remotely and returns only the verified identity', async () => {
    const fetchMock = vi
      .fn()
      .mockResolvedValue(
        new Response(
          JSON.stringify({ id, email: 'test@example.com', secret: 'excluded' }),
        ),
      );
    vi.stubGlobal('fetch', fetchMock);
    expect(await service.verifyToken('token')).toEqual({
      id,
      email: 'test@example.com',
    });
    expect(fetchMock).toHaveBeenCalledWith(
      'https://example.supabase.co/auth/v1/user',
      expect.objectContaining({
        headers: { apikey: 'public-test-key', Authorization: 'Bearer token' },
      }),
    );
  });

  it('rejects expired or invalid tokens', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue(new Response('{}', { status: 401 })),
    );
    await expect(service.verifyToken('invalid')).rejects.toMatchObject({
      status: 401,
    });
  });

  it('sanitizes connectivity failures', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockRejectedValue(new Error('sensitive details')),
    );
    await expect(service.verifyToken('token')).rejects.toMatchObject({
      status: 503,
      message: 'Authentication is unavailable',
    });
  });
});
