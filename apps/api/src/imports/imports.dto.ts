import { ApiProperty } from '@nestjs/swagger';
import {
  Equals,
  IsIn,
  IsString,
  IsUUID,
  MaxLength,
  MinLength,
} from 'class-validator';
export class PreviewImportDto {
  @ApiProperty({ description: 'Contenido base64, máximo 8 MB decodificado' })
  @IsString()
  @MinLength(40)
  @MaxLength(11184812)
  backupBase64!: string;
  @ApiProperty({ enum: ['-06:00', '+00:00'] })
  @IsIn(['-06:00', '+00:00'])
  dateOffset!: string;
}
export class ConfirmImportDto {
  @ApiProperty() @IsUUID('4') previewId!: string;
  @ApiProperty() @IsString() @MinLength(1) @MaxLength(100) name!: string;
  @ApiProperty() @Equals(true) confirm!: boolean;
}
