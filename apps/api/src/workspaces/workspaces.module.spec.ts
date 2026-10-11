import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { DatabaseService } from '../database/database.service.js';
import { AuthService } from '../auth/auth.service.js';
import { WorkspacesModule } from './workspaces.module.js';
import { WorkspacesService } from './workspaces.service.js';

describe('WorkspacesModule dependency wiring', () => {
  it('initializes the real module graph without connecting to external services', async () => {
    const module = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, ignoreEnvFile: true }),
        WorkspacesModule,
      ],
    })
      .overrideProvider(DatabaseService)
      .useValue({ withUser: vi.fn() })
      .overrideProvider(AuthService)
      .useValue({ verifyToken: vi.fn() })
      .compile();
    try {
      await module.init();
      expect(module.get(WorkspacesService)).toBeInstanceOf(WorkspacesService);
    } finally {
      await module.close();
    }
  });
});
