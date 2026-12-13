import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AppController } from './app.controller.js';
import { AppService } from './app.service.js';
import { DatabaseModule } from './database/database.module.js';
import { AuthModule } from './auth/auth.module.js';
import { AccountsModule } from './accounts/accounts.module.js';
import { CategoriesModule } from './categories/categories.module.js';
import { TransactionsModule } from './transactions/transactions.module.js';
import { ImportsModule } from './imports/imports.module.js';
import { StatisticsModule } from './statistics/statistics.module.js';
import { SettingsModule } from './settings/settings.module.js';
import { WorkspacesModule } from './workspaces/workspaces.module.js';
import { McpModule } from './mcp/mcp.module.js';
import { InboxModule } from './inbox/inbox.module.js';

@Module({
  imports: [
    ConfigModule.forRoot({ cache: true, isGlobal: true }),
    DatabaseModule,
    AuthModule,
    AccountsModule,
    CategoriesModule,
    TransactionsModule,
    ImportsModule,
    StatisticsModule,
    SettingsModule,
    WorkspacesModule,
    McpModule,
    InboxModule,
  ],
  controllers: [AppController],
  providers: [AppService],
})
export class AppModule {}
