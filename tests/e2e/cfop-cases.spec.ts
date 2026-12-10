import { expect, test } from '@playwright/test'

test('browses all CFOP cases by direct URL', async ({ page }) => {
  await page.goto('/algorithms/')
  await expect(page.getByRole('link', { name: '公式', exact: true })).toHaveCount(0)
  await expect(page.getByRole('heading', { name: '三阶 CFOP 案例', level: 1 })).toBeVisible()

  for (const [id, count] of [['f2l', 41], ['oll', 57], ['pll', 21]] as const) {
    await expect(page.locator(`#${id}`).getByRole('img')).toHaveCount(count)
  }
  await expect(page.getByRole('img', { name: 'F2L 3 三面图', exact: true })).toBeVisible()
  const visibleTargetStickers = await page.locator('#f2l svg').evaluateAll(
    diagrams => diagrams.map(diagram => diagram.querySelectorAll('.target-sticker').length),
  )
  expect(visibleTargetStickers).toEqual(Array(41).fill(5))
  await expect(page.locator('#oll-27').getByText('Sune', { exact: true })).toBeVisible()
  await expect(page.locator('#pll-ua').getByText('Ua Perm', { exact: true })).toBeVisible()
  await expect(page.locator('#pll-ua svg line')).toHaveCount(3)
  await expect(page.locator('#pll-f svg line')).toHaveCount(2)

  await page.getByRole('link', { name: 'OLL 57' }).click()
  await expect(page).toHaveURL('/algorithms/#oll')
  await expect(page.locator('#title-oll')).toBeInViewport()

  await page.getByRole('link', { name: '切换到英文' }).click()
  await expect(page).toHaveURL('/en/algorithms/#oll')
  await expect(page.getByRole('heading', { name: '3×3 CFOP Cases', level: 1 })).toBeVisible()
})

test('keeps the case grid and navigation within a narrow viewport', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 740 })
  await page.goto('/en/algorithms/')
  await expect(page.getByRole('link', { name: 'Algorithms', exact: true })).toHaveCount(0)
  await expect(page.locator('#f2l-1 svg')).toBeInViewport()
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320)
})
