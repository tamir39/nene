import { Body, Controller, Get, Header, HttpCode, Post } from '@nestjs/common';
import { Public } from '../auth/public.decorator.js';
import { AccountAccessService } from './account-access.service.js';
import {
  completeAccessInput,
  requestCodeInput,
} from './account-access.validation.js';

@Public()
@Controller('account-access')
export class AccountAccessController {
  constructor(private readonly accountAccess: AccountAccessService) {}

  @Get('status')
  @Header('Cache-Control', 'no-store')
  status(): { enabled: boolean } {
    return { enabled: this.accountAccess.isEnabled() };
  }

  @Post('codes')
  @HttpCode(202)
  @Header('Cache-Control', 'no-store')
  requestCode(@Body() body: unknown) {
    return this.accountAccess.requestCode(requestCodeInput(body));
  }

  @Post('complete')
  @HttpCode(200)
  @Header('Cache-Control', 'no-store')
  complete(@Body() body: unknown) {
    return this.accountAccess.complete(completeAccessInput(body));
  }
}
