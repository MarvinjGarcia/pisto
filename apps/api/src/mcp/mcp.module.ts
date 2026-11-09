import { Module } from '@nestjs/common';
import { AccountsModule } from '../accounts/accounts.module.js';
import { AuthModule } from '../auth/auth.module.js';
import { DatabaseModule } from '../database/database.module.js';
import { StatisticsModule } from '../statistics/statistics.module.js';
import { TransactionsModule } from '../transactions/transactions.module.js';
import { McpController } from './mcp.controller.js';
import { McpDiscoveryController } from './mcp.discovery.controller.js';
import { McpService } from './mcp.service.js';

@Module({
  imports: [
    AuthModule,
    DatabaseModule,
    AccountsModule,
    TransactionsModule,
    StatisticsModule,
  ],
  controllers: [McpController, McpDiscoveryController],
  providers: [McpService],
})
export class McpModule {}
