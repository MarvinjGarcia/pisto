import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsIn,
  IsISO8601,
  IsOptional,
  IsString,
  MaxLength,
} from 'class-validator';
import { MovementDto } from '../transactions/transactions.dto.js';

/** Un correo tal como lo manda el script de Gmail. */
export class BankEmailDto {
  @ApiProperty({ example: 'BAC <notificacion_hn@baccredomatic.com>' })
  @IsString()
  @MaxLength(320)
  from: string;
  @ApiProperty()
  @IsString()
  @MaxLength(500)
  subject: string;
  @ApiProperty({ example: '2026-12-13T16:32:09Z' })
  @IsISO8601({ strict: true })
  receivedAt: string;
  @ApiProperty({ description: 'Plain-text body of the email.' })
  @IsString()
  @MaxLength(200_000)
  text: string;
}

export class PendingQueryDto {
  @ApiPropertyOptional({ enum: ['pending', 'discarded'], default: 'pending' })
  @IsOptional()
  @IsIn(['pending', 'discarded'])
  status: 'pending' | 'discarded' = 'pending';
}

/** Confirmar es guardar el movimiento, tal como quedó tras revisarlo. */
export class ConfirmPendingDto extends MovementDto {}
