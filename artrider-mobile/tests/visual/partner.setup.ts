import { test as setup } from '@playwright/test';
import { loginAndSave, readCredentials } from './login';

setup('login Partner (solo lectura)', async ({ page }) => {
  await loginAndSave(page, readCredentials('partner'), 'tests/.auth/partner.json');
});
