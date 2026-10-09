import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import { DatabaseModule } from '../database/database.module.js';
import { ImportsController } from './imports.controller.js';
import { ImportsService } from './imports.service.js';
@Module({
  imports: [AuthModule, DatabaseModule],
  controllers: [ImportsController],
  providers: [ImportsService],
})
export class ImportsModule {}
