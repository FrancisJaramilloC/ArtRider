import { test as setup } from '@playwright/test';
import { loginAndSave, readCredentials } from './login';
import { RIDER_STATE } from './paths';

setup('login Rider (solo lectura)', async ({ page }) => {
  await loginAndSave(page, readCredentials('rider'), RIDER_STATE);
});
