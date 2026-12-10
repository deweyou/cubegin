import {test,expect} from '@playwright/test';

test('final-state net follows the applied formula and recovers from invalid input', async ({ page }) => {
  await page.goto('/en/playground/scramble/');
  const net = page.locator('#event-net svg');
  await expect(net).toBeVisible();
  const scrambled = await net.innerHTML();
  const formula = page.getByLabel('Algorithm', { exact: true });
  const apply = page.getByRole('button', { name: 'Preview final state' });
  await expect(apply).toHaveCount(0);
  await formula.fill('');
  await apply.click();
  await expect(page.locator('#event-net')).toHaveAccessibleName(/ · Solved$/);
  const solved = await net.innerHTML();
  expect(solved).not.toBe(scrambled);
  await formula.fill('nonsense');
  await apply.click();
  await expect(page.locator('#workbench-error')).toBeVisible();
  expect(await net.innerHTML()).toBe(solved);
  await formula.fill("R U R' U'");
  await apply.click();
  await expect(page.locator('#workbench-error')).toHaveCount(0);
  expect(await net.innerHTML()).toBe(scrambled);
  await expect(apply).toHaveCount(0);
});
