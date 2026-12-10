import {test,expect} from '@playwright/test';
import {selectOption,countOptions} from './playground-controls';

test.beforeEach(async({page})=>{
  await page.goto('/playground/scramble/');
  await expect(page.locator('#event')).toBeEnabled();
});

test('workbench entry redirects preserve share parameters in both languages', async ({ request }) => {
  const redirects = [
    ['/playground', '/playground/scramble/'],
    ['/en/playground', '/en/playground/scramble/'],
    ['/render-playground', '/playground/render/'],
    ['/en/render-playground', '/en/playground/render/'],
  ];
  const query = '?alg=R%2B%2B+D--&case=a&case=b';
  for (const [source, target] of redirects) {
    for (const suffix of ['', '/']) {
      const response = await request.get(source + suffix + query, { maxRedirects: 0 });
      expect(response.status()).toBe(308);
      const redirect = new URL(response.headers().location!, response.url());
      expect(redirect.pathname).toBe(target);
      expect(redirect.searchParams.get('alg')).toBe('R++ D--');
      expect(redirect.searchParams.getAll('case')).toEqual(['a', 'b']);
    }
  }
});

test('catalogs are visible and standard events generate final nets and support multi-blind',{tag:'@p0'},async({page})=>{
  expect(await countOptions(page,'event')).toBe(18);
  await selectOption(page,'event','555');
  await expect(page.locator('#event-net')).toHaveAccessibleName(/五阶/);
  await selectOption(page,'event','222');
  await page.getByRole('button',{name:'生成项目打乱',exact:true}).click();
  await expect(page.locator('#event-algorithm')).not.toHaveValue('');
  await selectOption(page,'event','333mbld');
  await page.getByRole('button',{name:'高级选项',exact:true}).click();
  await page.locator('#blind-count').fill('2');
  await page.getByRole('button',{name:'生成项目打乱',exact:true}).click();
  expect(await countOptions(page,'multi-blind-puzzle')).toBe(2);
  await selectOption(page,'multi-blind-puzzle','2');
  await expect(page.locator('#event-net')).toHaveAccessibleName(/第 2 个/);
  await expect(page.locator('#workbench-error')).toHaveCount(0);
});

test('training supports project filtering, weights, orientation and subgroup generation',async({page})=>{
  await page.getByRole('tab',{name:'训练打乱'}).click();
  await expect(page.locator('#training-event')).toHaveText('三阶');
  await page.locator('#training-event').click();
  await expect(page.locator('[data-option="minx"]')).toBeVisible();
  await expect(page.getByRole('option', {name:'全部项目',exact:true})).toHaveCount(0);
  await page.keyboard.press('Escape');
  await expect(page.locator('#training-type')).toHaveText('333.pll');
  await page.locator('#training-type').click();
  await expect(page.locator('[data-option="333.pll"]')).toBeVisible();
  await expect(page.locator('[data-option="minx.s2l"]')).toHaveCount(0);
  await page.keyboard.press('Escape');
  await expect(page.locator('#training-cases')).toBeDisabled();
  await expect(page.locator('#training-cases')).toHaveText('全部案例');
  await page.getByRole('checkbox',{name:'按出现频率抽取案例'}).check();
  await page.getByRole('button',{name:'高级选项',exact:true}).click();
  await selectOption(page,'bottom-color','white');
  await selectOption(page,'front-color','green');
  await page.getByRole('button',{name:'生成训练打乱',exact:true}).click();
  await expect(page.getByRole('complementary',{name:'打乱设置'})).toContainText('底面 white / 正面 green');
  await expect(page.locator('#event-net')).toHaveAccessibleName(/333[.]pll/);
  await expect(page.locator('#training-generate')).toBeEnabled();
  await selectOption(page,'training-event','minx');
  await expect(page.locator('#training-type')).toBeEnabled();
  await selectOption(page,'training-type','minx.s2l');
  await expect(page.locator('#training-cases')).toBeDisabled();
  await expect(page.locator('#bottom-color')).toBeHidden();
  await page.getByRole('button',{name:'生成训练打乱',exact:true}).click();
  await expect(page.locator('#event-net')).toHaveAccessibleName(/minx[.]s2l/);
  await expect(page.locator('#training-generate')).toBeEnabled();
  await page.reload();
  await expect(page.locator('#training-event')).toHaveText('五魔方');
  await expect(page.locator('#training-type')).toHaveText('minx.s2l');
  await expect(page.locator('#event-net svg')).toHaveCount(1);
  await expect(page.locator('#workbench-error')).toHaveCount(0);
});

test('site navigation opens the localized playground and generated algorithms can be copied',async({page,context})=>{
  await context.grantPermissions(['clipboard-read','clipboard-write']);
  await page.setViewportSize({width:320,height:720});
  await page.goto('/en/');
  const nav=page.getByRole('navigation',{name:/Main navigation|主导航/});
  await expect(nav.getByRole('link')).toHaveText(['Home']);
  await expect(nav.getByRole('link',{name:'Home',exact:true})).toHaveAttribute('aria-current','page');
  await nav.getByRole('button',{name:'Playground',exact:true}).click();
  await page.getByRole('menuitem',{name:'Scramble Generator',exact:true}).click();
  await expect(page).toHaveURL(/\/en\/playground\/scramble\/?$/);
  await page.getByRole('link',{name:'Cubegin',exact:true}).click();
  await expect(page).toHaveURL(/\/en\/?$/);
  await nav.getByRole('button',{name:'Playground',exact:true}).click();
  await page.getByRole('menuitem',{name:'Scramble Generator',exact:true}).click();
  await expect(nav.getByRole('button',{name:'Playground',exact:true})).toHaveAttribute('data-active','true');
  await expect(page.getByRole('heading', { name: 'Scramble Generator' })).toHaveCount(1);
  await selectOption(page,'event','777');
  const formula=page.getByLabel('Algorithm',{exact:true});
  const original=await formula.inputValue();
  const height=(await formula.boundingBox())!.height;
  await page.getByRole('button',{name:'Generate scramble'}).click();
  await expect(formula).not.toHaveValue(original);
  expect((await formula.boundingBox())!.height).toBeGreaterThan(height);
  expect(await formula.evaluate(element=>element.scrollHeight-element.clientHeight)).toBeLessThanOrEqual(1);
  const settings=page.getByRole('complementary',{name:'Scramble settings'});
  await settings.getByRole('button',{name:'Copy scramble'}).click();
  await expect(settings.getByRole('button',{name:'Scramble copied'})).toBeVisible();
  expect(await page.evaluate(()=>navigator.clipboard.readText())).toEqual(await formula.inputValue());
  await page.getByRole('link',{name:'Switch to Simplified Chinese'}).click();
  await expect.poll(() => new URL(page.url()).pathname).toMatch(/^\/playground\/scramble\/?$/);
  await expect(page.getByRole('tab',{name:'标准打乱'})).toBeVisible();
  expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
  await expect(nav.getByRole('link')).toHaveText(['首页']);
  await expect(nav.getByRole('button',{name:'调试台',exact:true})).toHaveAttribute('data-active','true');
  await nav.getByRole('link',{name:'首页',exact:true}).click();
  await expect(page).toHaveURL(/^http:\/\/[^/]+\/$/);
});

test('training settings survive reload, sharing, language and mode changes', async ({ page, context }) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  await page.getByRole('tab', { name: '训练打乱' }).click();
  await expect(page.getByRole('tab', { name: '训练打乱' })).toHaveAttribute('aria-selected', 'true');
  await expect(page).toHaveURL('/playground/scramble/');
  await page.reload();
  await expect(page.getByRole('tab', { name: '训练打乱' })).toHaveAttribute('aria-selected', 'true');
  await expect(page.locator('#training-cases')).toBeDisabled();
  await page.getByRole('button', { name: '高级选项', exact: true }).click();
  await page.locator('#training-seed').fill('42');
  await page.locator('#training-generate').click();
  await expect(page.locator('#training-algorithm')).toBeVisible();
  const unrestricted = await page.locator('#training-algorithm').textContent();
  const details = await page.getByRole('complementary', { name: '打乱设置' }).innerText();
  const excludedCase = details.includes(' · H') ? '333.pll.y' : '333.pll.h';
  await page.getByRole('button', { name: '分享配置' }).click();
  const url = new URL(await page.evaluate(() => navigator.clipboard.readText()));
  expect(url.searchParams.has('filter')).toBe(false);
  url.searchParams.set('filter', 'all');
  url.searchParams.set('case', excludedCase);
  await page.goto(url.href);
  await expect(page.locator('#training-event')).toHaveText('三阶');
  await expect(page.locator('#training-cases')).toBeDisabled();
  await expect(page.locator('#training-cases')).toHaveText('全部案例');
  await page.locator('#training-generate').click();
  await expect(page.locator('#training-generate')).toBeEnabled();
  await expect(page.locator('#training-algorithm')).toHaveText(unrestricted!);
  await page.getByRole('link', { name: '切换到英文' }).click();
  await expect(page.locator('#training-cases')).toHaveText('All cases');
  await page.getByRole('tab', { name: 'Scramble', exact: true }).click();
  await expect(page).toHaveURL('/en/playground/scramble/');
  await expect(page.locator('#event-net svg')).toBeVisible();
  await page.reload();
  await expect(page.getByRole('tab', { name: 'Scramble', exact: true })).toHaveAttribute('aria-selected', 'true');
  await page.getByRole('tab', { name: 'Training', exact: true }).click();
  await expect(page.locator('#training-cases')).toHaveText('All cases');
});


test('refresh restores the selected multi-blind result and an unapplied formula', async ({ page }) => {
  await selectOption(page, 'event', '333mbld');
  await page.getByRole('button', { name: '高级选项', exact: true }).click();
  await page.locator('#blind-count').fill('2');
  await page.locator('#event-seed').fill('42');
  await page.locator('#event-generate').click();
  await selectOption(page, 'multi-blind-puzzle', '2');
  await expect(page.locator('#event-net')).toHaveAccessibleName(/第 2 个/);
  await page.getByLabel('项目公式', { exact: true }).fill('R U');
  await expect(page).toHaveURL('/playground/scramble/');
  const net = await page.locator('#event-net').innerHTML();
  await page.reload();
  await expect(page.locator('#event')).toHaveText('三阶多盲');
  await expect(page.getByLabel('项目公式', { exact: true })).toHaveValue('R U');
  await expect(page.locator('#multi-blind-puzzle')).toHaveText('第 2 个魔方');
  expect(await countOptions(page, 'multi-blind-puzzle')).toBe(2);
  await expect.poll(() => page.locator('#event-net').innerHTML()).toBe(net);
});
