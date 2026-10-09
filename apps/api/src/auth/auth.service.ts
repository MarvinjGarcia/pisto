import {
  Injectable,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

export interface AuthUser {
  id: string;
  email?: string;
}

@Injectable()
export class AuthService {
  constructor(private readonly config: ConfigService) {}

  async verifyToken(token: string): Promise<AuthUser> {
    const url = this.config.get<string>('SUPABASE_URL');
    const key = this.config.get<string>('SUPABASE_PUBLISHABLE_KEY');
    if (!url || !key)
      throw new ServiceUnavailableException('Authentication is not configured');
    let response: Response;
    try {
      response = await fetch(`${url.replace(/\/$/, '')}/auth/v1/user`, {
        headers: { apikey: key, Authorization: `Bearer ${token}` },
        signal: AbortSignal.timeout(5000),
      });
    } catch {
      throw new ServiceUnavailableException('Authentication is unavailable');
    }
    if (response.status === 401 || response.status === 403) {
      throw new UnauthorizedException('Invalid or expired session');
    }
    if (!response.ok)
      throw new ServiceUnavailableException('Authentication is unavailable');
    let user: AuthUser;
    try {
      user = (await response.json()) as AuthUser;
    } catch {
      throw new ServiceUnavailableException('Authentication is unavailable');
    }
    if (
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
        user?.id ?? '',
      )
    ) {
      throw new UnauthorizedException('Invalid session');
    }
    return { id: user.id, email: user.email };
  }
}
