import type { ExecutionContext } from '@nestjs/common';
import { AuthGuard } from './auth.guard.js';

const userId = '00000000-0000-0000-0000-000000000001';
const auth = { verifyToken: vi.fn().mockResolvedValue({ id: userId }) };
const guard = new AuthGuard(auth as never);
const jwt = (clientId?: string) =>
  `header.${Buffer.from(JSON.stringify({ sub: userId, ...(clientId ? { client_id: clientId } : {}) })).toString('base64url')}.signature`;
const context = (method: string, token: string) => {
  const request = { method, headers: { authorization: `Bearer ${token}` } };
  return {
    switchToHttp: () => ({ getRequest: () => request }),
  } as ExecutionContext;
};

describe('AuthGuard OAuth access', () => {
  it('allows read requests from verified OAuth users', async () => {
    expect(await guard.canActivate(context('GET', jwt('chatgpt-client')))).toBe(
      true,
    );
  });

  it('rejects write requests from OAuth clients', async () => {
    await expect(
      guard.canActivate(context('POST', jwt('chatgpt-client'))),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      guard.canActivate(context('PATCH', jwt('chatgpt-client'))),
    ).rejects.toMatchObject({ status: 403 });
  });

  it('keeps normal app sessions writable', async () => {
    expect(await guard.canActivate(context('POST', jwt()))).toBe(true);
  });
});
