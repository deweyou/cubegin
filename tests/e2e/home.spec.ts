import { expect, test } from '@playwright/test'

const appStoreId = '6838818301'
const appStoreUrl = `https://apps.apple.com/app/id${appStoreId}`

for (const { path, label } of [
  { path: '/', label: '从 App Store 下载' },
  { path: '/en/', label: 'Download on the App Store' },
]) {
  test(`opens Cubegin in the App Store from ${path}`, async ({ page }) => {
    await page.route(appStoreUrl, route => route.fulfill({ body: 'App Store' }))
    await page.goto(path)

    await expect(page).toHaveURL(path)
    await expect(page.locator('head meta[name="apple-itunes-app"]')).toHaveAttribute('content', `app-id=${appStoreId}`)

    const downloadLink = page.getByRole('link', { name: label, exact: true })
    await expect(downloadLink).toBeVisible()
    await downloadLink.click()
    await expect(page).toHaveURL(appStoreUrl)
  })
}
