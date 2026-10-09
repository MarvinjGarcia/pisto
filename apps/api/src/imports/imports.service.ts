import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  OnApplicationShutdown,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import { Worker } from 'node:worker_threads';
import { existsSync } from 'node:fs';
import { DatabaseService } from '../database/database.service.js';
import type { ImportPlan } from './adapters/money-manager.js';
import type { PreviewImportDto, ConfirmImportDto } from './imports.dto.js';
interface Preview {
  user: string;
  context: string;
  workspaceId: string;
  expires: number;
  plan: ImportPlan;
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
        'Tienes dos vistas previas abiertas. Espera 15 minutos o confirma una.',
      );
    if (
      !/^[A-Za-z0-9+/]+={0,2}$/.test(data.backupBase64) ||
      data.backupBase64.length % 4
    )
      throw new BadRequestException('Base64 inválido.');
    const buffer = Buffer.from(data.backupBase64, 'base64');
    if (buffer.length > 8 * 1024 * 1024)
      throw new BadRequestException('Máximo 8 MB.');
    const plan = await new Promise<ImportPlan>((resolve, reject) => {
      const worker = new Worker(
        `const {parentPort,workerData}=require('node:worker_threads');import(workerData.adapter).then(m=>{try{parentPort.postMessage({plan:m.parseBackup(Buffer.from(workerData.buffer),workerData.offset,workerData.user)});}catch(e){parentPort.postMessage({error:e.message});}}).catch(()=>parentPort.postMessage({error:'No pudimos leer el respaldo.'}));`,
        {
          eval: true,
          execArgv: [],
          workerData: {
            buffer,
            user,
            offset: data.dateOffset,
            adapter: new URL(
              existsSync(
                new URL('./adapters/money-manager.js', import.meta.url),
              )
                ? './adapters/money-manager.js'
                : './adapters/money-manager.ts',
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
        (result: { plan?: ImportPlan; error?: string }) => {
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
      expiresAt: new Date(expires).toISOString(),
      accounts: plan.accounts,
      categories: plan.categories,
      warnings: plan.warnings,
      movementCount: plan.movements.length,
      samples: plan.movements.slice(0, 10),
      existingWorkspaceId: existing?.workspace_id ?? null,
    };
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
        const result = await client.query<{ workspace_id: string }>(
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
}
