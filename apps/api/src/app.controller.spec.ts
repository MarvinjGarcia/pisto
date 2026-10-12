import { Test, TestingModule } from '@nestjs/testing';
import { AppController } from './app.controller.js';
import { AppService } from './app.service.js';
import { DatabaseService } from './database/database.service.js';

describe('AppController', () => {
  let appController: AppController;

  beforeEach(async () => {
    const app: TestingModule = await Test.createTestingModule({
      controllers: [AppController],
      providers: [AppService, { provide: DatabaseService, useValue: {} }],
    }).compile();

    appController = app.get<AppController>(AppController);
  });

  describe('system endpoints', () => {
    it('returns API metadata', () => {
      expect(appController.getInfo()).toEqual({
        name: 'money-manager-api',
        version: '0.1.0',
      });
    });

    it('returns a healthy status', () => {
      expect(appController.getHealth()).toMatchObject({ status: 'ok' });
    });

    it('keeps liveness responsive while a database readiness check is waiting', () => {
      const database = {
        checkConnection: () => new Promise(() => {}),
      } as unknown as DatabaseService;
      const controller = new AppController(new AppService(), database);
      void controller.getReadiness();
      expect(controller.getHealth()).toMatchObject({ status: 'ok' });
    });
  });
});
