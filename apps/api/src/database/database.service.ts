import {
  Injectable,
  HttpException,
  Logger,
  OnApplicationShutdown,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Pool, type PoolClient } from 'pg';
import { readFileSync } from 'node:fs';

@Injectable()
export class DatabaseService implements OnApplicationShutdown {
  private readonly pool: Pool | undefined;
  private readonly logger = new Logger(DatabaseService.name);

  private reportConnectionError(error: unknown) {
    const failure = error as { code?: unknown; message?: unknown } | null;
    const code =
      typeof failure?.code === 'string' &&
      /^[A-Z0-9_]{3,50}$/.test(failure.code)
        ? failure.code
        : typeof failure?.message === 'string' &&
            /timeout/i.test(failure.message)
          ? 'CONNECTION_TIMEOUT'
          : 'CONNECTION_FAILED';
    // Never log raw errors: they can contain credentials, SQL or financial data.
    this.logger.warn(`PostgreSQL connection failed: ${code}`);
  }

  constructor(config: ConfigService) {
    const connectionString = config.get<string>('DATABASE_URL');
    if (connectionString) {
      const caPath = config.get<string>('DATABASE_CA_CERT_PATH');
      // TLS certificate verification remains enabled. Never disable it for hosted databases.
      this.pool = new Pool({
        connectionString,
        ssl: {
          rejectUnauthorized: true,
          ...(caPath ? { ca: readFileSync(caPath, 'utf8') } : {}),
        },
        max: 5,
        // Hosted connections can take longer than five seconds to establish.
        // Keep a finite limit below the clients' 20-second write timeout.
        connectionTimeoutMillis: 15000,
        keepAlive: true,
        idleTimeoutMillis: 30000,
        // Server-side cancellation, not only a client timeout: a disconnected
        // HTTP caller must not leave SQL occupying the pool indefinitely.
        statement_timeout: 10000,
        idle_in_transaction_session_timeout: 15000,
      });
      this.pool.on('error', (error) => {
        this.reportConnectionError(error);
      });
    }
  }

  async checkConnection() {
    if (!this.pool) {
      throw new ServiceUnavailableException('Database is not configured');
    }
    try {
      await this.pool.query('SELECT 1');
      return { status: 'ok', database: 'connected' };
    } catch (error) {
      this.reportConnectionError(error);
      throw new ServiceUnavailableException('Database is unavailable');
    }
  }

  async onApplicationShutdown() {
    await this.pool?.end();
  }

  async withUser<T>(
    userId: string,
    operation: (client: PoolClient) => Promise<T>,
    repeatableRead = false,
  ): Promise<T> {
    if (!this.pool)
      throw new ServiceUnavailableException('Database is not configured');
    const client = await this.pool.connect().catch((error: unknown) => {
      this.reportConnectionError(error);
      throw new ServiceUnavailableException('Database is unavailable');
    });
    let discardClient = false;
    try {
      await client.query(
        repeatableRead ? 'BEGIN ISOLATION LEVEL REPEATABLE READ' : 'BEGIN',
      );
      // Administrative connection drops privileges for every user request.
      // SET LOCAL and transaction-local claims cannot leak through the pool.
      await client.query('SET LOCAL ROLE authenticated');
      await client.query(
        "SELECT set_config('request.jwt.claim.sub', $1, true)",
        [userId],
      );
      const result = await operation(client);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK').catch(() => {
        discardClient = true;
      });
      const code = (error as { code?: string } | null)?.code;
      if (code === '57014') {
        this.logger.warn('PostgreSQL operation cancelled: STATEMENT_TIMEOUT');
      }
      if (error instanceof HttpException) throw error;
      throw new ServiceUnavailableException(
        'Database operation is unavailable',
      );
    } finally {
      client.release(discardClient);
    }
  }

  async getIdentity(userId: string) {
    return this.withUser(userId, async (client) => {
      const profile = await client.query<{
        id: string;
        display_name: string;
        timezone: string;
      }>('SELECT id, display_name, timezone FROM public.profiles WHERE id=$1', [
        userId,
      ]);
      const workspaces = await client.query<{
        id: string;
        name: string;
        base_currency: string;
        role: string;
      }>(
        `SELECT w.id, w.name, w.base_currency, m.role
        FROM public.workspaces w JOIN public.workspace_members m ON m.workspace_id=w.id
        WHERE m.user_id=$1 ORDER BY w.created_at, w.id`,
        [userId],
      );
      return { profile: profile.rows[0] ?? null, workspaces: workspaces.rows };
    });
  }
}
