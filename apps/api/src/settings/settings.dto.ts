import { IsString, Length, Matches } from 'class-validator';
export class ProfileSettingsDto {
  @IsString()
  @Length(1, 100)
  displayName!: string;
  @IsString()
  @Length(1, 100)
  timezone!: string;
}
export class WorkspaceSettingsDto {
  @IsString()
  @Length(1, 100)
  name!: string;
  @Matches(/^[A-Z]{3}$/)
  baseCurrency!: string;
}
