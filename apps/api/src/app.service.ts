import { Injectable } from '@nestjs/common';

@Injectable()
export class AppService {
  getInfo() {
    return {
      name: 'money-manager-api',
      version: '0.1.0',
    };
  }

  getHealth() {
    return {
      status: 'ok',
      revision: process.env.RENDER_GIT_COMMIT ?? null,
      timestamp: new Date().toISOString(),
    };
  }
}
