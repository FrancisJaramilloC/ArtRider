import { test as setup } from '@playwright/test';
import { loginAndSave, readCredentials } from './login';

setup('login Rider (solo lectura)', async ({ page }) => {
  await loginAndSave(page, readCredentials('rider'), 'tests/.auth/rider.json');
});
