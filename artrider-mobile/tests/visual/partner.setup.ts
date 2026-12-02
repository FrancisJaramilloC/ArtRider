import { test as setup } from '@playwright/test';
import { loginAndSave, readCredentials } from './login';
import { PARTNER_STATE } from './paths';

setup('login Partner (solo lectura)', async ({ page }) => {
  await loginAndSave(page, readCredentials('partner'), PARTNER_STATE);
});
