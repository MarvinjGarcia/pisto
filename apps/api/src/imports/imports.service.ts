import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  OnApplicationShutdown,
  ServiceUnavailableException,
  PayloadTooLargeException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { Worker } from 'node:worker_threads';
import { existsSync } from 'node:fs';
import { DatabaseService } from '../database/database.service.js';
import { accountQuery } from '../accounts/account-query.js';
import type { ImportPlan } from './adapters/money-manager.js';
import { type PistoPlan, type PistoBackup } from './adapters/pisto.js';
import type { PreviewImportDto, ConfirmImportDto } from './imports.dto.js';
interface Preview {
  user: string;
  context: string;
  workspaceId: string;
  expires: number;
  plan: ImportPlan | PistoPlan;
  timer: ReturnType<typeof setTimeout>;
}
@Injectable()
export class ImportsService implements OnApplicationShutdown {
  private previews = new Map<string, Preview>();
  private workers = new Set<Worker>();
  constructor(private readonly database: DatabaseService) {}
  onApplicationShutdown() {
    for (const worker of this.workers) void worker.terminate();
    for (const preview of this.previews.values()) clearTimeout(preview.timer);
    this.previews.clear();
  }
  private async authorize(user: string, workspace: string) {
    await this.database.withUser(user, async (client) => {
      const result = await client.query(
        'SELECT role FROM public.workspace_members WHERE workspace_id=$1 AND user_id=$2',
        [workspace, user],
      );
      if (
        !['owner', 'admin', 'member'].includes(result.rows[0]?.role as string)
      )
        throw new ForbiddenException(
          'No tienes permiso para importar desde este espacio.',
        );
    });
  }
  async preview(user: string, context: string, data: PreviewImportDto) {
    await this.authorize(user, context);
    for (const [id, p] of this.previews)
      if (p.expires < Date.now()) {
        clearTimeout(p.timer);
        this.previews.delete(id);
      }
    if (this.workers.size >= 2 || this.previews.size >= 8)
      throw new ServiceUnavailableException(
        'Hay demasiadas vistas previas. Espera a que caduquen.',
      );
    if ([...this.previews.values()].filter((p) => p.user === user).length >= 2)
      throw new BadRequestException(
        'Tienes dos vistas previas abiertas. Espera a que caduquen (hasta 15 minutos).',
      );
    if (
      !/^[A-Za-z0-9+/]+={0,2}$/.test(data.backupBase64) ||
      data.backupBase64.length % 4
    )
      throw new BadRequestException('Base64 inválido.');
    const buffer = Buffer.from(data.backupBase64, 'base64');
    if (buffer.length > 8 * 1024 * 1024)
      throw new BadRequestException('Máximo 8 MB.');
    const native = /^[\s\uFEFF]*[[{]/.test(
      buffer.subarray(0, 128).toString('utf8'),
    );
    const adapterName = native ? 'pisto' : 'money-manager';
    const plan = await this.parse(buffer, user, data.dateOffset, adapterName);
    const previewId = randomUUID(),
      expires = Date.now() + 15 * 60 * 1000;
    const expiryTimer = setTimeout(
      () => this.previews.delete(previewId),
      15 * 60 * 1000,
    );
    expiryTimer.unref();
    this.previews.set(previewId, {
      user,
      context,
      workspaceId: randomUUID(),
      expires,
      plan,
      timer: expiryTimer,
    });
    const existing = await this.database.withUser(
      user,
      async (client) =>
        (
          await client.query(
            'SELECT workspace_id FROM public.import_runs WHERE user_id=$1 AND source_hash=$2',
            [user, plan.hash],
          )
        ).rows[0] as { workspace_id: string } | undefined,
    );
    return {
      previewId,
      format: native ? 'pisto' : 'money_manager',
      expiresAt: new Date(expires).toISOString(),
      accounts: plan.accounts,
      categories: plan.categories,
      warnings: plan.warnings,
      movementCount: plan.movements.length,
      samples: plan.movements.slice(0, 10).map((m) =>
        'entries' in m
          ? {
              id: m.id,
              kind: m.kind,
              accountId: (
                m.entries.find((e) => BigInt(e.amountMinor) < 0n) ??
                m.entries[0]!
              ).accountId,
              amountMinor: BigInt(
                (
                  m.entries.find((e) => BigInt(e.amountMinor) < 0n) ??
                  m.entries[0]!
                ).amountMinor,
              )
                .toString()
                .replace('-', ''),
              occurredAt: m.occurredAt,
              note: m.note,
              cancelled: m.deletedAt !== null,
            }
          : m,
      ),
      existingWorkspaceId: existing?.workspace_id ?? null,
    };
  }
  private parse(
    buffer: Buffer,
    user: string,
    offset: string,
    adapterName: 'pisto' | 'money-manager',
  ) {
    if (this.workers.size >= 2)
      throw new ServiceUnavailableException(
        'Hay un respaldo en proceso. Intenta nuevamente en unos momentos.',
      );
    return new Promise<ImportPlan | PistoPlan>((resolve, reject) => {
      const worker = new Worker(
        `const {parentPort,workerData}=require('node:worker_threads');import(workerData.adapter).then(m=>{try{const b=Buffer.from(workerData.buffer);parentPort.postMessage({plan:m.parsePistoBackup?m.parsePistoBackup(b,workerData.user):m.parseBackup(b,workerData.offset,workerData.user)});}catch(e){parentPort.postMessage({error:e.message});}}).catch(()=>parentPort.postMessage({error:'No pudimos leer el respaldo.'}));`,
        {
          eval: true,
          execArgv: [],
          workerData: {
            buffer,
            user,
            offset,
            adapter: new URL(
              existsSync(
                new URL(`./adapters/${adapterName}.js`, import.meta.url),
              )
                ? `./adapters/${adapterName}.js`
                : `./adapters/${adapterName}.ts`,
              import.meta.url,
            ).href,
          },
          resourceLimits: { maxOldGenerationSizeMb: 128 },
        },
      );
      this.workers.add(worker);
      const timer = setTimeout(() => {
        reject(
          new BadRequestException(
            'La lectura del respaldo superó 15 segundos.',
          ),
        );
        void worker.terminate();
      }, 15000);
      worker.once(
        'message',
        (result: { plan?: ImportPlan | PistoPlan; error?: string }) => {
          clearTimeout(timer);
          void worker.terminate();
          if (result.plan) resolve(result.plan);
          else
            reject(
              new BadRequestException(result.error ?? 'Respaldo inválido.'),
            );
        },
      );
      worker.once('error', () => {
        clearTimeout(timer);
        reject(new BadRequestException('No pudimos leer el respaldo.'));
      });
      worker.once('exit', () => {
        clearTimeout(timer);
        this.workers.delete(worker);
        reject(new BadRequestException('Lectura interrumpida.'));
      });
    });
  }
  async confirm(user: string, context: string, data: ConfirmImportDto) {
    if (data.confirm !== true)
      throw new BadRequestException('Confirma la vista previa.');
    const preview = this.previews.get(data.previewId);
    if (
      !preview ||
      preview.user !== user ||
      preview.context !== context ||
      preview.expires < Date.now()
    )
      throw new BadRequestException(
        'Vista previa inválida o caducada. Selecciona el respaldo nuevamente.',
      );
    const { plan } = preview;
    return this.database.withUser(user, async (client) => {
      try {
        const result =
          'source' in plan
            ? await client.query<{ workspace_id: string }>(
                'SELECT private.import_pisto_backup($1,$2,$3,$4,$5::jsonb) AS workspace_id',
                [
                  context,
                  preview.workspaceId,
                  data.name,
                  plan.hash,
                  JSON.stringify(plan.data),
                ],
              )
            : await client.query<{ workspace_id: string }>(
                'SELECT private.import_money_manager($1,$2,$3,$4,$5,$6::jsonb,$7::jsonb,$8::jsonb) AS workspace_id',
                [
                  context,
                  preview.workspaceId,
                  data.name,
                  plan.hash,
                  plan.offset,
                  JSON.stringify(plan.accounts),
                  JSON.stringify(plan.categories),
                  JSON.stringify(plan.movements),
                ],
              );
        return {
          workspaceId: result.rows[0]!.workspace_id,
          accounts: plan.accounts.length,
          categories: plan.categories.length,
          movements: plan.movements.length,
        };
      } catch (error) {
        const code = (error as { code?: string }).code;
        if (code === '42501') throw new ForbiddenException();
        if (code === '23505')
          throw new ConflictException(
            'Este respaldo ya fue importado o existe un conflicto.',
          );
        if (['22023', '23514', '23503', '22P02', 'P0002'].includes(code ?? ''))
          throw new BadRequestException(
            'No se pudo conciliar el respaldo. No se guardó ningún dato.',
          );
        throw error;
      }
    });
  }

  async exportBackup(user: string, workspace: string): Promise<PistoBackup> {
    const backup = await this.database.withUser(
      user,
      async (client) => {
        const space = (
          await client.query<{ name: string; base_currency: string }>(
            'SELECT name,base_currency FROM public.workspaces WHERE id=$1',
            [workspace],
          )
        ).rows[0];
        if (!space)
          throw new ForbiddenException('No tienes acceso a este espacio.');
        const accounts = await client.query<{
          data: PistoBackup['accounts'][number];
        }>(
          `SELECT json_build_object('id',a.id,'name',a.name,'currency',a.currency,'kind',a.kind,'color',a.color,'icon',a.icon,'cardDesign',a.card_design,'includeInTotal',a.include_in_total,'archivedAt',a.archived_at,'createdAt',a.created_at,'expectedMinor',a.balance_minor) data
        FROM (${accountQuery}) a ORDER BY a.id LIMIT 101`,
          [workspace],
        );
        const categories = await client.query<{
          data: PistoBackup['categories'][number];
        }>(
          `SELECT json_build_object('id',id,'name',name,'kind',kind,'color',color,'icon',icon,'archivedAt',archived_at) data FROM public.categories WHERE workspace_id=$1 ORDER BY id LIMIT 1003`,
          [workspace],
        );
        const movements = await client.query<{
          data: PistoBackup['movements'][number];
        }>(
          `SELECT json_build_object('id',t.id,'kind',t.kind,'categoryId',t.category_id,'occurredAt',t.occurred_at,'createdAt',t.created_at,'deletedAt',t.deleted_at,'note',t.note,'entries',coalesce((SELECT json_agg(json_build_object('accountId',e.account_id,'currency',e.currency,'amountMinor',e.amount_minor::text) ORDER BY e.account_id) FROM public.transaction_entries e WHERE e.workspace_id=t.workspace_id AND e.transaction_id=t.id),'[]'::json)) data
        FROM public.financial_transactions t WHERE t.workspace_id=$1 ORDER BY t.id LIMIT 10001`,
          [workspace],
        );
        const backup: PistoBackup = {
          format: 'pisto',
          version: 1,
          exportedAt: new Date().toISOString(),
          workspace: { name: space.name, baseCurrency: space.base_currency },
          accounts: accounts.rows.map((r) => r.data),
          categories: categories.rows.map((r) => r.data),
          movements: movements.rows.map((r) => r.data),
        };
        const bytes = Buffer.byteLength(JSON.stringify(backup));
        if (
          bytes > 8 * 1024 * 1024 ||
          backup.accounts.length > 100 ||
          backup.categories.length > 1002 ||
          backup.movements.length > 10000
        )
          throw new PayloadTooLargeException(
            'El espacio excede los límites de respaldo (8 MB / 10,000 movimientos). No se exportó parcialmente.',
          );
        return backup;
      },
      true,
    );
    // Validate off the HTTP event loop, after releasing the database connection.
    await this.parse(
      Buffer.from(JSON.stringify(backup)),
      user,
      '+00:00',
      'pisto',
    );
    return backup;
  }
}
