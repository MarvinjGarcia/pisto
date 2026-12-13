import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import { DatabaseModule } from '../database/database.module.js';
import { TransactionsModule } from '../transactions/transactions.module.js';
import { InboxController, InboxIngestController } from './inbox.controller.js';
import { InboxService } from './inbox.service.js';

@Module({
  imports: [AuthModule, DatabaseModule, TransactionsModule],
  controllers: [InboxIngestController, InboxController],
  providers: [InboxService],
})
export class InboxModule {}
