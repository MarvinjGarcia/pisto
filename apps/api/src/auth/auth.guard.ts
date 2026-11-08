import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import type { FastifyRequest } from 'fastify';
import { AuthService, type AuthUser } from './auth.service.js';

export type AuthenticatedRequest = FastifyRequest & { user: AuthUser };

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly auth: AuthService) {}

  async canActivate(context: ExecutionContext) {
    const request = context.switchToHttp().getRequest<AuthenticatedRequest>();
    const match = /^Bearer ([^\s]+)$/i.exec(
      request.headers.authorization ?? '',
    );
    if (!match) throw new UnauthorizedException('A bearer token is required');
    request.user = await this.auth.verifyToken(match[1]);
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      try {
        const payload = JSON.parse(
          Buffer.from(match[1].split('.')[1], 'base64url').toString('utf8'),
        ) as Record<string, unknown>;
        if (typeof payload.client_id === 'string' && payload.client_id)
          throw new ForbiddenException('OAuth connections are read only');
      } catch (error) {
        if (error instanceof ForbiddenException) throw error;
        // verifyToken already validated the bearer token. A non-JWT session
        // cannot be classified as an OAuth connection here.
      }
    }
    return true;
  }
}
