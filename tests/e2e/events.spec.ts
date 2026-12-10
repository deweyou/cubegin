import {test,expect} from '@playwright/test';
import {selectOption} from './playground-controls';
const cases=[['222','R U F'],['333',"M E S Rw x y2"],['444','Rw U 3Fw'],['555','3Rw U M'],['666','3Rw U 4Fw'],['777','M 3Rw U'],['pyram',"R U l b'"],['skewb','R U B'],['minx',"R++ D-- U R F2'"],['fto','U R BL BR'],['sq1','(1,0) / (0,3) /'],['clock','UR3+ y2 U2- z R1+ x2 ALL5+']];
test('all final-state nets use the Worker SDK',async({page})=>{
 test.setTimeout(90000);
 await page.setViewportSize({width:1080,height:1200});await page.goto('/playground/scramble/');
 const values=[];
 const eventSelect=page.locator('#event');
 for(const [event,algorithm] of cases) {
  await selectOption(page,'event',event);
  await expect(eventSelect).toBeEnabled();
  const formula=page.getByLabel('项目公式',{exact:true});
  if (await formula.inputValue() !== algorithm) {
   await formula.fill(algorithm);
   await page.getByRole('button',{name:'查看最终状态',exact:true}).click();
  }
  await expect(eventSelect).toBeEnabled();
  await expect(page.locator('#workbench-error')).toHaveCount(0);
  const net=await page.locator('#event-net').innerHTML();
  values.push({event,net});
 }
 await page.setContent('<style>body{margin:0;font:14px system-ui;background:#f4f6f7}#grid{display:grid;grid-template-columns:repeat(4,250px);gap:8px;padding:12px}.cell{background:white;text-align:center}svg{display:block;width:250px;height:250px}</style><div id="grid"></div>');
 await page.locator('#grid').evaluate((grid,values)=>{grid.replaceChildren();for(const value of values){const cell=document.createElement('div');cell.className='cell';cell.innerHTML=`<p>${value.event}</p>${value.net}`;grid.append(cell);} }, values);
 await expect(page.locator('#grid svg')).toHaveCount(12);
 await expect(page.locator('#grid')).toHaveScreenshot('all-events-net.png');
});
test('the final net fits a narrow viewport without a player',async({page})=>{
 await page.setViewportSize({width:390,height:820});await page.goto('/playground/scramble/?event=sq1&alg=(1,0)+%2F');
 const stage = page.locator('.workbench-stage');
 const settings = page.getByRole('complementary', { name: '打乱设置' });
 await expect(stage.locator('svg')).toBeVisible();
 const mobileStage = (await stage.boundingBox())!;
 const mobileSettings = (await settings.boundingBox())!;
 expect(mobileSettings.y).toBeGreaterThan(mobileStage.y + mobileStage.height);
 await expect(page.getByRole('button',{name:'播放',exact:true})).toHaveCount(0);
 expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
 await page.setViewportSize({width:1218,height:1000});
 const desktopStage = (await stage.boundingBox())!;
 const desktopSettings = (await settings.boundingBox())!;
 expect(desktopSettings.x).toBeGreaterThan(desktopStage.x + desktopStage.width);
 expect(desktopSettings.y).toBe(desktopStage.y);
});
