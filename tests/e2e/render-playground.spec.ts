import { expect, test } from '@playwright/test'
import type { Locator, Page } from '@playwright/test'
import { readFile } from 'node:fs/promises'
import { eventLabel } from '../../apps/web/app/lib/playground'

async function selectPuzzle(page: Page, id: string) {
  await page.getByRole('combobox', { name: 'Puzzle' }).click()
  await page.getByRole('option', { name: eventLabel(id, true), exact: true }).click()
}

async function editColor(page: Page, name: string, hex: string) {
  await page.getByRole('button', { name, exact: true }).click()
  const dialog = page.getByRole('dialog', { name, exact: true })
  await expect(dialog).toHaveCSS('background-color', 'rgb(255, 255, 255)')
  const gradient = dialog.locator('[data-part="area-background"]')
  await expect(gradient).toHaveCSS('background-image', /linear-gradient/)
  expect((await gradient.boundingBox())!.height).toBeGreaterThan(100)
  const input = dialog.getByRole('textbox', { name: 'HEX', exact: true })
  await input.fill(hex)
  await input.press('Enter')
  await page.keyboard.press('Escape')
  await expect(input).toBeHidden()
}

function useSvgRenderer(page: Page) {
  return page.addInitScript(() => {
    const getContext = HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext = function (this: HTMLCanvasElement, type: string) {
      return type === 'webgl2' ? null : getContext.call(this, type)
    } as typeof getContext
  })
}

function stickerTriangles(svg: Locator, fill: string) {
  return svg.evaluate(async (element, color) => {
    await new Promise<void>(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve())))
    return [...element.querySelectorAll('path')]
      .filter(path => path.style.fill === color && path.style.fillOpacity === '1')
      .reduce((count, path) => count + (path.getAttribute('d')?.match(/M/g)?.length ?? 0), 0)
  }, fill)
}

const puzzles = [
  { id: '222', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: '333', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: '444', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: '555', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: '666', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: '777', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: 'fto', diagram: 'Edge in front', faces: ['All'] },
  { id: 'sq1', diagram: 'Top', faces: ['L', 'D', 'B'] },
  { id: 'minx', diagram: 'Top', faces: ['BL', 'BR', 'DBL', 'DBR', 'D'] },
  { id: 'pyram', diagram: 'Top', faces: ['L', 'R', 'D'] },
  { id: 'skewb', diagram: 'Diagram', faces: ['L', 'B', 'D'] },
]

test('the top menu switches between localized workbenches and marks the current page', async ({ page }) => {
  await page.goto('/playground/render/')
  await expect(page.getByRole('heading', { name: '魔方渲染', exact: true })).toHaveCount(1)
  await expect(page.getByRole('img', { name: '魔方渲染预览' })).toHaveAttribute('data-puzzle', '333')
  const chineseMenu = page.getByRole('button', { name: '调试台', exact: true })
  await expect(chineseMenu).toHaveAttribute('aria-expanded', 'false')
  await expect(page.getByRole('navigation', { name: '调试台切换' })).toHaveCount(0)
  await chineseMenu.press('Enter')
  await expect(page.getByRole('menuitem', { name: '魔方渲染', exact: true })).toHaveAttribute('aria-current', 'page')
  await page.keyboard.press('Escape')
  await expect(chineseMenu).toBeFocused()
  await chineseMenu.click()
  await page.getByRole('menuitem', { name: '打乱生成', exact: true }).click()
  await expect(page).toHaveURL(/\/playground\/scramble\/$/)
  await expect(chineseMenu).toHaveAttribute('aria-expanded', 'false')
  await page.getByRole('link', { name: '切换到英文', exact: true }).click()

  const englishMenu = page.getByRole('button', { name: 'Playground', exact: true })
  await englishMenu.click()
  await expect(page.getByRole('menuitem', { name: 'Scramble Generator', exact: true })).toHaveAttribute('aria-current', 'page')
  await page.getByRole('menuitem', { name: 'Puzzle Renderer', exact: true }).click()
  await expect(page).toHaveURL(/\/en\/playground\/render\/$/)
  await expect(page.getByRole('heading', { name: 'Puzzle Renderer', exact: true })).toHaveCount(1)
  await englishMenu.click()
  await expect(page.getByRole('menuitem', { name: 'Puzzle Renderer', exact: true })).toHaveAttribute('aria-current', 'page')
  await expect(page.getByRole('link', { name: '3×3 case SVGs' })).toHaveCount(0)
})

test('every render model keeps its move when switching to its alternate view', async ({ page }) => {
  await page.goto('/en/playground/render/')
  const puzzle = page.getByRole('combobox', { name: 'Puzzle' })
  const scene = page.getByRole('img', { name: 'Puzzle render preview' })
  const step = page.locator('[data-render-step]')
  const next = page.getByRole('button', { name: 'Next move' })
  const settings = page.getByRole('complementary', { name: 'Render settings' })
  await puzzle.click()
  await expect(page.getByRole('option')).toHaveCount(puzzles.length + 1)
  await page.keyboard.press('Escape')
  const distancePanel = settings.getByRole('button', { name: 'Hidden-face distance' })
  await expect(distancePanel).toHaveAttribute('aria-expanded', 'false')
  await distancePanel.press('Enter')

  for (const { id, diagram, faces } of puzzles) {
    await selectPuzzle(page, id)
    await expect(scene).toHaveAttribute('data-puzzle', id)
    await expect(scene.locator('canvas, svg')).toBeVisible()
    await expect(settings.getByRole('slider')).toHaveCount(faces.length)
    for (const face of faces) {
      await expect(settings.getByRole('slider', { name: face === 'All' ? 'All hidden-face distances' : face + ' face distance', exact: true })).toBeVisible()
    }
    await next.click()
    await expect(step).toHaveText(/^1 \/ /)
    await page.getByRole('button', { name: 'Orbit', exact: true }).click()
    const alternate = page.getByRole('button', { name: diagram, exact: true })
    await alternate.click()
    await expect(alternate).toHaveAttribute('aria-pressed', 'true')
    await expect(step).toHaveText(/^1 \/ /)

    if (id === 'fto') {
      await expect(scene).toHaveAttribute('data-camera', 'free')
      await expect(settings.getByRole('slider')).toHaveCount(1)
    } else {
      await expect(scene).toHaveAttribute('data-camera', 'fixed')
      await expect(page.getByRole('button', { name: 'Orbit', exact: true })).toBeDisabled()
      await expect(page.getByRole('button', { name: 'Spin', exact: true })).toBeDisabled()
      await expect(settings.getByRole('slider')).toHaveCount(0)
      if (id === '333') {
        const lowerLayers = settings.getByRole('checkbox', { name: 'Show lower layers' })
        await expect(lowerLayers).toBeChecked()
        await lowerLayers.uncheck()
        await expect(step).toHaveText(/^1 \/ /)
        await lowerLayers.check()
      }
    }
  }
})

for (const graphics of ['default', 'svg'] as const) {
  test(`Clock plays its hands, pins and flip in the ${graphics} renderer`, async ({ page }) => {
    if (graphics === 'svg') {
      await useSvgRenderer(page)
    } else {
      await page.addInitScript(() => {
        const getContext = HTMLCanvasElement.prototype.getContext
        HTMLCanvasElement.prototype.getContext = function (this: HTMLCanvasElement, type: string, attributes?: WebGLContextAttributes) {
          return getContext.call(this, type, type === 'webgl2' ? { ...attributes, preserveDrawingBuffer: true } : attributes)
        } as typeof getContext
      })
    }

    await page.goto('/en/playground/render/')
    await selectPuzzle(page, 'clock')
    const scene = page.getByRole('img', { name: 'Puzzle render preview' })
    const frame = scene.locator('canvas, svg')
    const progress = page.locator('[data-render-step]')
    await expect(scene).toHaveAttribute('data-puzzle', 'clock')
    await page.getByRole('button', { name: 'Face-on' }).click()
    await expect(scene).toHaveAttribute('data-view', 'face')
    await expect(page.getByRole('checkbox', { name: 'Show hidden faces' })).toHaveCount(0)

    const sample = () => frame.evaluate(async element => {
      await new Promise<void>(resolve => requestAnimationFrame(() => resolve()))
      if (element instanceof HTMLCanvasElement) {
        const context = element.getContext('webgl2')!
        const pixel = new Uint8Array(4)
        context.readPixels(Math.floor(element.width * 0.47), Math.floor(element.height * 0.53), 1, 1,
          context.RGBA, context.UNSIGNED_BYTE, pixel)
        return [pixel[0], pixel[1], pixel[2]].join(',')
      }
      const svg = element as SVGSVGElement
      const { width, height } = svg.viewBox.baseVal
      const point = new DOMPoint(-width * 0.03, -height * 0.03)
      const paths = Array.from(svg.querySelectorAll('path')).reverse()
      const surface = paths.find(path => path.isPointInFill(point))
      return surface ? getComputedStyle(surface).fill.replace(/[^0-9,]/g, '') : undefined
    })
    const pixels = () => frame.evaluate(async element => {
      await new Promise<void>(resolve => requestAnimationFrame(() => resolve()))
      return element instanceof HTMLCanvasElement ? element.toDataURL() : element.innerHTML
    })
    await expect.poll(sample).toBe('204,221,238')
    const initial = await pixels()

    const next = page.getByRole('button', { name: 'Next move' })
    await next.click()
    await expect(progress).toHaveText('1 / 3')
    await expect.poll(pixels).not.toBe(initial)
    await expect.poll(sample).toBe('204,221,238')

    await next.click()
    await expect(progress).toHaveText('2 / 3')
    await expect.poll(sample).toBe('17,51,102')

    await page.getByRole('button', { name: 'Restart' }).click()
    await expect(progress).toHaveText('0 / 3')
    await expect.poll(pixels).toBe(initial)
    await page.getByRole('button', { name: 'Play', exact: true }).click()
    await expect(progress).toHaveText('3 / 3')
    await expect.poll(sample).toBe('17,51,102')
  })
}

test('moving a distance slider and changing the camera change the rendered scene', async ({ page }) => {
  await page.addInitScript(() => {
    const original = HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext = function (this: HTMLCanvasElement, type: string, attributes?: WebGLContextAttributes) {
      return original.call(this, type, type === 'webgl2' ? { ...attributes, preserveDrawingBuffer: true } : attributes)
    } as typeof original
  })
  await page.goto('/en/playground/render/')
  const scene = page.getByRole('img', { name: 'Puzzle render preview' })
  await expect(scene).toHaveAttribute('data-puzzle', '333')
  const rendered = scene.locator('canvas, svg')
  const pixels = () => rendered.evaluate(element => element instanceof HTMLCanvasElement ? element.toDataURL() : element.innerHTML)
  const blank = await rendered.evaluate(element => {
    if (!(element instanceof HTMLCanvasElement)) return ''
    const canvas = document.createElement('canvas')
    canvas.width = element.width
    canvas.height = element.height
    return canvas.toDataURL()
  })
  await expect.poll(pixels).not.toBe(blank)
  const previous = await pixels()
  const distancePanel = page.getByRole('button', { name: 'Hidden-face distance' })
  await distancePanel.click()
  const left = page.getByRole('slider', { name: 'L face distance', exact: true })
  await left.focus()
  await left.press('End')
  await expect(left).toHaveAttribute('aria-valuenow', '45')
  await expect.poll(pixels).not.toBe(previous)
  const expandedPixels = await pixels()
  await distancePanel.click()
  await expect(left).toHaveCount(0)
  await expect.poll(pixels).toBe(expandedPixels)
  await distancePanel.click()
  await expect(left).toHaveAttribute('aria-valuenow', '45')

  await page.getByRole('button', { name: 'Reset', exact: true }).click()
  await expect(left).toHaveAttribute('aria-valuenow', '16')
  await expect.poll(pixels).toBe(previous)

  const hidden = page.getByRole('checkbox', { name: 'Show hidden faces' })
  await hidden.uncheck()
  await expect(distancePanel).toHaveCount(0)
  await expect(left).toHaveCount(0)
  await expect.poll(pixels).not.toBe(previous)
  await hidden.check()
  await expect(distancePanel).toBeVisible()
  await expect.poll(pixels).toBe(previous)

  const playback = page.getByRole('slider', { name: 'Playback step' })
  await playback.press('End')
  await expect(page.locator('[data-render-step]')).toHaveText('4 / 4')
  await playback.press('Home')
  await expect.poll(pixels).toBe(previous)

  await page.getByRole('button', { name: 'Orbit', exact: true }).click()
  await expect(scene).toHaveAttribute('data-camera', 'free')
  const rect = (await scene.boundingBox())!
  await page.mouse.move(rect.x + rect.width * 0.5, rect.y + rect.height * 0.5)
  await page.mouse.down()
  await page.mouse.move(rect.x + rect.width * 0.5 + rect.height * 0.23, rect.y + rect.height * 0.5, { steps: 5 })
  await page.mouse.up()
  await expect.poll(pixels).not.toBe(previous)
  const opposite = await pixels()
  // Once L faces the camera, the same slider must move the hidden R face.
  await left.press('End')
  await expect.poll(async () => (await pixels()) !== opposite).toBe(true)
  await page.getByRole('button', { name: 'Reset', exact: true }).click()
  await expect.poll(pixels).toBe(opposite)

  await page.getByRole('button', { name: 'Spin', exact: true }).click()
  await expect(scene).toHaveAttribute('data-camera', 'spin')
  const spinStart = await pixels()
  await expect.poll(pixels).not.toBe(spinStart)

  await page.getByRole('button', { name: 'Fixed', exact: true }).click()
  await expect.poll(pixels).toBe(previous)

  await selectPuzzle(page, 'minx')
  await expect(scene).toHaveAttribute('data-puzzle', 'minx')
  await page.getByRole('button', { name: 'Orbit', exact: true }).click()
  await page.mouse.move(rect.x + rect.width * 0.5, rect.y + rect.height * 0.5)
  await page.mouse.down()
  await page.mouse.move(rect.x + rect.width * 0.5 + rect.height * 0.24, rect.y + rect.height * 0.56, { steps: 5 })
  await page.mouse.up()
  for (const face of ['BL', 'BR', 'DBL', 'DBR', 'D']) {
    const slider = page.getByRole('slider', { name: face + ' face distance', exact: true })
    const baseline = await pixels()
    const initial = await slider.getAttribute('aria-valuenow')
    await slider.press('Home')
    await expect.poll(async () => (await pixels()) !== baseline, { message: face + ' controls a visible panel after orbiting' }).toBe(true)
    await page.getByRole('button', { name: 'Reset', exact: true }).click()
    await expect(slider).toHaveAttribute('aria-valuenow', initial!)
    await expect.poll(async () => (await pixels()) === baseline).toBe(true)
  }
})

test('sticker puzzles expose their own orientation choices and palette', async ({ page }) => {
  await page.goto('/en/playground/render/')
  const scene = page.getByRole('img', { name: 'Puzzle render preview' })
  await expect(scene).toHaveAttribute('data-puzzle', '333')
  await page.getByRole('button', { name: 'Orientation', exact: true }).click()
  await page.getByRole('button', { name: 'Colors', exact: true }).click()
  const faces = page.getByRole('button', { name: /^[A-Z]+ face color$/ })
  const faceToggles = page.getByRole('checkbox', { name: /^Keep [A-Z]+ face color$/ })
  const counts: Record<string, { top: number, front: number, palette: number }> = {
    fto: { top: 8, front: 3, palette: 8 },
    sq1: { top: 2, front: 4, palette: 6 },
    minx: { top: 12, front: 5, palette: 12 },
    pyram: { top: 4, front: 3, palette: 4 },
  }
  for (const { id } of puzzles) {
    await selectPuzzle(page, id)
    await expect(scene).toHaveAttribute('data-puzzle', id)
    const expected = counts[id] ?? { top: 6, front: 4, palette: 6 }
    const topName = id === 'pyram' ? 'Base (D)' : id === 'minx' ? 'Top (D)' : 'Top (U)'
    const top = page.getByRole('combobox', { name: topName, exact: true })
    const front = page.getByRole('combobox', { name: id === 'minx' ? 'Front (DBL)' : 'Front (F)', exact: true })
    await expect(faces).toHaveCount(expected.palette)
    await expect(faceToggles).toHaveCount(expected.palette)
    await expect(top).toHaveText(id === 'minx' || id === 'pyram' ? 'D' : 'U')
    await expect(front).toHaveText(id === 'minx' ? 'DBL' : 'F')
    await top.click()
    const options = page.getByRole('option')
    await expect(options).toHaveCount(expected.top)
    const alternate = id === 'sq1' ? 'D' : 'F'
    await options.getByText(alternate, { exact: true }).click()
    await expect(top).toHaveText(alternate)
    await front.click()
    await expect(options).toHaveCount(expected.front)
    await page.keyboard.press('Escape')
  }
  await selectPuzzle(page, '333')
  await expect(scene).toHaveAttribute('data-puzzle', '333')
  await expect(page.getByRole('combobox', { name: 'Top (U)', exact: true })).toHaveText('F')
})

test('Megaminx reports the faces of the current view while retaining the selected rotation', async ({ page }) => {
  await page.goto('/en/playground/render/')
  await selectPuzzle(page, 'minx')
  await page.getByRole('button', { name: 'Orientation', exact: true }).click()
  const perspectiveTop = page.getByRole('combobox', { name: 'Top (D)', exact: true })
  const perspectiveFront = page.getByRole('combobox', { name: 'Front (DBL)', exact: true })
  const top = page.getByRole('combobox', { name: 'Top (U)', exact: true })
  const front = page.getByRole('combobox', { name: 'Front (F)', exact: true })
  await page.getByRole('button', { name: 'Top', exact: true }).click()
  await expect(top).toHaveText('U')
  await expect(front).toHaveText('F')
  await page.getByRole('button', { name: 'Perspective', exact: true }).click()
  await expect(perspectiveTop).toHaveText('D')
  await expect(perspectiveFront).toHaveText('DBL')

  await perspectiveTop.click()
  await page.getByRole('option', { name: 'U', exact: true }).click()
  await perspectiveFront.click()
  await page.getByRole('option', { name: 'F', exact: true }).click()
  await page.getByRole('button', { name: 'Top', exact: true }).click()
  await expect(top).toHaveText('D')
  await expect(front).toHaveText('DBL')
  await page.getByRole('button', { name: 'Perspective', exact: true }).click()
  await expect(perspectiveTop).toHaveText('U')
  await expect(perspectiveFront).toHaveText('F')
})

test('FTO camera presets place the named orientation faces in the expected positions', async ({ page }) => {
  await useSvgRenderer(page)
  await page.goto('/en/playground/render/')
  await selectPuzzle(page, 'fto')
  const svg = page.locator('[data-puzzle="fto"] svg')
  const faceCenters = () => svg.evaluate(element => {
    const colors = ['rgb(255, 255, 255)', 'rgb(0, 221, 0)', 'rgb(255, 0, 0)', 'rgb(136, 0, 136)', 'rgb(0, 0, 255)']
    return colors.map(color => {
      const boxes = [...element.querySelectorAll('path')]
        .filter(path => path.style.fill === color && path.style.fillOpacity === '1')
        .map(path => path.getBBox())
      if (!boxes.length) return null
      const middle = (axis: 'x' | 'y', size: 'width' | 'height') =>
        (Math.min(...boxes.map(box => box[axis])) + Math.max(...boxes.map(box => box[axis] + box[size]))) / 2
      return { x: middle('x', 'width'), y: middle('y', 'height') }
    })
  })
  await page.getByRole('button', { name: 'Orientation', exact: true }).click()
  const top = page.getByRole('combobox', { name: 'Top (U)', exact: true })
  const front = page.getByRole('combobox', { name: 'Front (F)', exact: true })
  await expect(top).toHaveText('U')
  await expect(front).toHaveText('F')
  await expect.poll(async () => {
    const [white, green, red, purple] = await faceCenters()
    return Boolean(white && green && red && purple && white.y < green.y && purple.x < red.x)
  }).toBe(true)

  await page.getByRole('button', { name: 'Edge in front', exact: true }).click()
  await expect(top).toHaveText('R')
  await expect(front).toHaveText('F')
  await expect.poll(async () => {
    const [white, , red, purple, blue] = await faceCenters()
    return Boolean(white && red && purple && blue && red.y < white.y && blue.x < purple.x)
  }).toBe(true)
  await top.click()
  await page.getByRole('option', { name: 'L', exact: true }).click()
  await expect(top).toHaveText('L')
  await page.getByRole('button', { name: 'Corner in front', exact: true }).click()
  await page.getByRole('button', { name: 'Edge in front', exact: true }).click()
  await expect(top).toHaveText('L')
})

test('Skewb diagram keeps both unfolded faces inside a narrow preview', async ({ page }) => {
  await useSvgRenderer(page)
  await page.setViewportSize({ width: 940, height: 1220 })
  await page.goto('/en/playground/render/')
  await selectPuzzle(page, 'skewb')
  const scene = page.locator('[data-puzzle="skewb"]')
  await expect(scene.locator('svg')).toBeVisible()
  await page.getByRole('button', { name: 'Diagram', exact: true }).click()

  const checkWingMargins = () => scene.locator('svg').evaluate(svg => {
    const view = svg.viewBox.baseVal
    const wings = [...svg.querySelectorAll('path')].filter(path =>
      /rgb\(255,128,0\)|rgb\(0,0,255\)/.test(path.style.fill.replaceAll(' ', '')))
    if (wings.length < 2) return 0
    const points = wings.map(path => path.getBBox())
    const left = Math.min(...points.map(box => box.x))
    const right = Math.max(...points.map(box => box.x + box.width))
    return Math.min(left - view.x, view.x + view.width - right) / view.width
  })

  await expect.poll(checkWingMargins).toBeGreaterThan(0.025)
  await page.setViewportSize({ width: 390, height: 844 })
  await expect.poll(checkWingMargins).toBeGreaterThan(0.025)
})

test('cube top views draw each joined sticker as one SVG path', async ({ page }) => {
  await useSvgRenderer(page)
  await page.setViewportSize({ width: 1280, height: 900 })
  await page.goto('/en/playground/render/')
  for (const order of [2, 3, 4, 5, 6, 7]) {
    const id = String(order).repeat(3)
    await selectPuzzle(page, id)
    const diagram = page.locator(`[data-puzzle="${id}"] svg`)
    const upperFaceTriangles = () => stickerTriangles(diagram, 'rgb(255, 255, 255)')
    await expect.poll(upperFaceTriangles).toBeGreaterThan(order ** 2 * 2)
    await page.getByRole('button', { name: 'Top', exact: true }).click()
    await expect(diagram.locator('path[stroke][fill]')).toHaveCount(order ** 2 + 4 * order)
    await page.getByRole('button', { name: 'Perspective', exact: true }).click()
    await expect.poll(upperFaceTriangles).toBeGreaterThan(order ** 2 * 2)
  }
})

test('2–7 top views keep the joined stickers during top-layer turns', async ({ page }) => {
  test.setTimeout(40000)
  await useSvgRenderer(page)
  await page.goto('/en/playground/render/')
  const scene = page.getByRole('img', { name: 'Puzzle render preview' })
  const diagram = scene.locator('svg')
  const joined = diagram.locator('path[stroke][fill]')
  for (const order of [2, 3, 4, 5, 6, 7]) {
    const id = String(order).repeat(3)
    await selectPuzzle(page, id)
    await expect(scene).toHaveAttribute('data-puzzle', id)
    await page.getByRole('button', { name: 'Top', exact: true }).click()
    await page.getByRole('textbox', { name: 'Algorithm', exact: true }).fill('U')
    await page.getByRole('button', { name: 'Apply algorithm' }).click()
    const count = order ** 2 + 4 * order
    await expect(joined).toHaveCount(count)
    await expect(page.locator('[data-render-step]')).toHaveText('0 / 1')

    const midFrameCounts = await diagram.evaluate(async svg => {
      const paths = () => [...svg.querySelectorAll('path[stroke][fill]')]
      const start = paths().map(path => path.getAttribute('d')).join(',')
      const counts: number[] = []
      const step = document.querySelector('[data-render-step]')
      const play = document.querySelector<HTMLButtonElement>('button[aria-label="Play"]')
      if (!play || !step) throw new Error('Missing playback controls')
      const deadline = performance.now() + 4000
      play.click()
      while (step.textContent?.trim() === '0 / 1' && performance.now() < deadline) {
        await new Promise<void>(resolve => requestAnimationFrame(() => resolve()))
        const current = paths()
        if (step.textContent?.trim() === '0 / 1' && current.map(path => path.getAttribute('d')).join(',') !== start) {
          counts.push(current.length)
        }
      }
      return counts
    })
    expect(midFrameCounts.length).toBeGreaterThan(0)
    expect(new Set(midFrameCounts)).toEqual(new Set([count]))
    await expect(page.locator('[data-render-step]')).toHaveText('1 / 1')
  }
})

test('the top view side colors meet at each diagonal seam with or without lower layers', async ({ page }) => {
  await page.setViewportSize({ width: 1400, height: 950 })
  await page.goto('/en/playground/render/')
  await page.getByRole('button', { name: 'Top', exact: true }).click()
  const preview = page.getByRole('img', { name: 'Puzzle render preview' })
  const corners = async () => {
    const screenshot = await preview.screenshot()
    return page.evaluate(async bytes => {
      const pixels = Uint8Array.from(atob(bytes), character => character.charCodeAt(0))
      const image = await createImageBitmap(new Blob([pixels], { type: 'image/png' }))
      const canvas = document.createElement('canvas')
      canvas.width = image.width
      canvas.height = image.height
      const context = canvas.getContext('2d')!
      context.drawImage(image, 0, 0)
      // Sample the diagonals between the folded side colors. A gap shows the pale background or dark plastic.
      return [0.158, 0.170, 0.182, 0.194].flatMap(offset => [offset, 1 - offset].flatMap(x => [offset, 1 - offset].map(y => {
        const rgb = [...context.getImageData(Math.round(x * image.width), Math.round(y * image.height), 1, 1).data].slice(0, 3)
        return Math.max(...rgb) - Math.min(...rgb)
      })))
    }, screenshot.toString('base64'))
  }
  const lowerLayers = page.getByRole('checkbox', { name: 'Show lower layers' })
  await expect(lowerLayers).toBeChecked()
  await expect.poll(async () => Math.min(...await corners())).toBeGreaterThan(100)
  await lowerLayers.uncheck()
  await expect.poll(async () => Math.min(...await corners())).toBeGreaterThan(100)
})

test('Megaminx, Pyraminx and Skewb keep their rounded outlines across views', async ({ page }) => {
  await useSvgRenderer(page)
  await page.setViewportSize({ width: 1280, height: 900 })
  await page.goto('/en/playground/render/')
  for (const [id, view, color] of [
    ['minx', 'Top', 'rgb(255, 255, 255)'],
    ['pyram', 'Top', 'rgb(0, 255, 0)'],
    ['skewb', 'Diagram', 'rgb(0, 255, 0)'],
  ]) {
    await selectPuzzle(page, id)
    const svg = page.locator(`[data-puzzle="${id}"] svg`)
    const triangles = () => stickerTriangles(svg, color)
    await expect.poll(triangles).toBeGreaterThan(50)
    const perspective = await triangles()
    const leftWing = await stickerTriangles(svg, 'rgb(255, 128, 0)')
    await page.getByRole('button', { name: view, exact: true }).click()
    await expect.poll(triangles).toBe(perspective)
    if (id === 'skewb') {
      await expect.poll(() => stickerTriangles(svg, 'rgb(255, 128, 0)')).toBe(leftWing * 2)
    }
  }
})

test('downloads the current diagram as a transparent PNG through the SVG renderer', async ({ page }) => {
  await useSvgRenderer(page)
  await page.goto('/en/playground/render/')
  await expect(page.locator('[data-puzzle="333"] svg')).toBeVisible()
  await page.getByRole('button', { name: 'Next move' }).click()
  await expect(page.locator('[data-render-step]')).toHaveText('1 / 4')
  await page.getByRole('button', { name: 'Top', exact: true }).click()
  await page.getByRole('button', { name: 'Orientation', exact: true }).click()
  await page.getByRole('button', { name: 'Colors', exact: true }).click()
  const top = page.getByRole('combobox', { name: 'Top (U)', exact: true })
  const swatch = (face: string) => page.getByRole('button', { name: face + ' face color', exact: true })
    .locator('[data-part="swatch"]')
  const selectTop = async (face: string) => {
    await top.click()
    await page.getByRole('option', { name: face, exact: true }).click()
  }
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(255, 255, 255)')
  await selectTop('F')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(0, 255, 0)')
  await editColor(page, 'U face color', '#123456')
  await selectTop('U')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(255, 255, 255)')
  await expect(swatch('F')).toHaveCSS('background-color', 'rgb(18, 52, 86)')
  await selectTop('F')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(18, 52, 86)')
  await expect(page.locator('[data-render-step]')).toHaveText('1 / 4')

  const background = page.getByRole('combobox', { name: 'Background', exact: true })
  const stage = page.locator('.workbench-stage')
  const pngPixels = async () => {
    const [download] = await Promise.all([
      page.waitForEvent('download'),
      page.getByRole('button', { name: 'Download PNG' }).click(),
    ])
    expect(download.suggestedFilename()).toBe('cubegin-333-top-1.png')
    const file = await readFile(await download.path())
    expect([file.readUInt32BE(16), file.readUInt32BE(20)]).toEqual([1400, 1400])
    return page.evaluate(async bytes => {
      const image = await createImageBitmap(new Blob([Uint8Array.from(atob(bytes), character => character.charCodeAt(0))], { type: 'image/png' }))
      const canvas = document.createElement('canvas')
      canvas.width = image.width
      canvas.height = image.height
      const context = canvas.getContext('2d')!
      context.drawImage(image, 0, 0)
      return [
        [...context.getImageData(0, 0, 1, 1).data],
        [...context.getImageData(image.width >> 1, image.height >> 1, 1, 1).data],
      ]
    }, file.toString('base64'))
  }
  await expect(background).toHaveText('Default')
  await background.click()
  await expect(page.getByRole('option')).toHaveText(['Default', 'Transparent', 'Custom'])
  await page.getByRole('option', { name: 'Transparent', exact: true }).click()
  await expect(stage).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)')
  expect(await pngPixels()).toEqual([[0, 0, 0, 0], [18, 52, 86, 255]])
  await background.click()
  await page.getByRole('option', { name: 'Custom', exact: true }).click()
  await editColor(page, 'Background color', '#1a355d')
  await expect(stage).toHaveCSS('background-color', 'rgb(26, 53, 93)')
  expect(await pngPixels()).toEqual([[26, 53, 93, 255], [18, 52, 86, 255]])
  const topPicker = page.getByRole('button', { name: 'U face color', exact: true })
  const topToggle = page.getByRole('checkbox', { name: 'Keep U face color', exact: true })
  await expect(topToggle).toBeChecked()
  await topToggle.uncheck()
  await expect(topPicker).toHaveAttribute('aria-expanded', 'false')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(107, 114, 128)')
  expect(await pngPixels()).toEqual([[26, 53, 93, 255], [107, 114, 128, 255]])
  await editColor(page, 'Unselected color', '#3f4044')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(63, 64, 68)')
  expect(await pngPixels()).toEqual([[26, 53, 93, 255], [63, 64, 68, 255]])
  await topPicker.click()
  await page.getByRole('group', { name: 'Sticker visibility', exact: true })
    .getByRole('button', { name: 'Hide', exact: true }).click()
  await page.keyboard.press('Escape')
  expect(await pngPixels()).toEqual([[26, 53, 93, 255], [17, 24, 39, 255]])
  await selectTop('U')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(255, 255, 255)')
  await expect(swatch('F')).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)')
  await page.getByRole('checkbox', { name: 'Keep F face color', exact: true }).check()
  await expect(swatch('F')).toHaveCSS('background-color', 'rgb(18, 52, 86)')
  await selectTop('F')
  await page.getByRole('button', { name: 'Reset colors', exact: true }).click()
  await expect(top).toHaveText('F')
  await expect(swatch('U')).toHaveCSS('background-color', 'rgb(0, 255, 0)')
})

test('updates the puzzle icon and shows the apply button for unapplied edits', async ({ page }) => {
  await page.goto('/en/playground/render/')
  await expect(page.locator('[data-puzzle="333"]')).toBeVisible()
  const picker = page.getByRole('combobox', { name: 'Puzzle' })
  const icon = picker.locator('[aria-hidden="true"][style*="mask-image"]')
  await expect(icon).toHaveCount(1)
  const cubeIcon = await icon.evaluate(element => getComputedStyle(element).maskImage)
  expect(cubeIcon).not.toBe('none')
  await selectPuzzle(page, 'minx')
  await expect(page.locator('[data-puzzle="minx"]')).toBeVisible()
  await expect.poll(() => icon.evaluate(element => getComputedStyle(element).maskImage)).not.toBe(cubeIcon)

  const apply = page.getByRole('button', { name: 'Apply algorithm' })
  const input = page.getByLabel('Algorithm', { exact: true })
  await expect(input).toHaveAttribute('placeholder', 'Enter an algorithm')
  await expect(apply).toHaveCount(0)
  const loaded = await input.inputValue()
  await input.fill('R U')
  await expect(apply).toBeVisible()
  await input.fill(loaded)
  await expect(apply).toHaveCount(0)
  await input.fill('R U')
  await apply.click()
  await expect(page.locator('[data-render-step]')).toHaveText('0 / 2')
  await expect(apply).toHaveCount(0)
})

test('cancels a video export and downloads a playable full replay without moving the preview', async ({ page }) => {
  await page.goto('/en/playground/render/')
  await expect(page.locator('[data-puzzle="333"]')).toBeVisible()
  await page.getByRole('button', { name: 'Colors', exact: true }).click()
  await editColor(page, 'U face color', '#ee0099')
  await page.getByRole('checkbox', { name: 'Keep F face color', exact: true }).uncheck()
  await editColor(page, 'Unselected color', '#536271')
  await page.getByRole('combobox', { name: 'Background', exact: true }).click()
  await page.getByRole('option', { name: 'Custom', exact: true }).click()
  await editColor(page, 'Background color', '#1a355d')
  const progress = page.locator('[data-render-step]')
  await page.getByRole('slider', { name: 'Playback step' }).press('End')
  await expect(progress).toHaveText('4 / 4')

  const button = page.getByRole('button', { name: 'Download video' })
  await button.click()
  await page.getByRole('button', { name: 'Cancel', exact: true }).click()
  await expect(button).toBeEnabled()

  const [download] = await Promise.all([page.waitForEvent('download'), button.click()])
  await expect(progress).toHaveText('4 / 4')
  const name = download.suggestedFilename()
  expect(name).toMatch(/^cubegin-333-perspective\.(mp4|webm)$/)
  const file = await readFile(await download.path())
  const result = await page.evaluate(async ({ bytes, type }) => {
    const url = URL.createObjectURL(new Blob([Uint8Array.from(atob(bytes), character => character.charCodeAt(0))], { type }))
    const video = document.createElement('video')
    try {
      video.muted = true
      video.src = url
      document.body.append(video)
      await new Promise<void>((resolve, reject) => {
        video.onloadeddata = () => resolve()
        video.onerror = () => reject(new Error('Could not decode the exported video.'))
      })
      const canvas = document.createElement('canvas')
      canvas.width = canvas.height = 64
      const context = canvas.getContext('2d')!
      const pixels = () => {
        context.drawImage(video, 0, 0, 64, 64)
        return canvas.toDataURL()
      }
      const first = pixels()
      let customColorPixels = 0
      let dimmedPixels = 0
      let hasBackgroundColor = false
      function sampleColors() {
        context.drawImage(video, 0, 0, 64, 64)
        const frame = context.getImageData(0, 0, 64, 64).data
        let count = 0
        let grayCount = 0
        for (let index = 0; index < frame.length; index += 4) {
          if (Math.abs(frame[index]! - 238) < 25 && frame[index + 1]! < 25 && Math.abs(frame[index + 2]! - 153) < 25) count++
          if (Math.abs(frame[index]! - 83) < 16 && Math.abs(frame[index + 1]! - 98) < 16 && Math.abs(frame[index + 2]! - 113) < 16) grayCount++
        }
        customColorPixels = Math.max(customColorPixels, count)
        dimmedPixels = Math.max(dimmedPixels, grayCount)
        hasBackgroundColor ||= Math.abs(frame[0]! - 26) < 15 && Math.abs(frame[1]! - 53) < 15 && Math.abs(frame[2]! - 93) < 15
      }
      sampleColors()
      video.ontimeupdate = sampleColors
      await video.play()
      await new Promise<void>(resolve => { video.onended = () => resolve() })
      return { duration: video.currentTime, size: Math.max(video.videoWidth, video.videoHeight), moved: first !== pixels(), customColorPixels, dimmedPixels, hasBackgroundColor }
    } finally {
      video.remove()
      URL.revokeObjectURL(url)
    }
  }, { bytes: file.toString('base64'), type: name.endsWith('.mp4') ? 'video/mp4' : 'video/webm' })
  expect(result.size).toBe(960)
  expect(result.duration).toBeGreaterThan(1)
  expect(result.moved).toBe(true)
  expect(result.customColorPixels).toBeGreaterThan(30)
  expect(result.dimmedPixels).toBeGreaterThan(30)
  expect(result.hasBackgroundColor).toBe(true)
})


test('render settings and paused position survive reload and switching workbenches', async ({ page }) => {
  await page.goto('/en/render-playground/?event=minx&alg=R%2B%2B+D--+U&step=1&hidden=0&background=%23ddeeff&utm_source=test')
  const scene = page.getByRole('img', { name: 'Puzzle render preview' })
  const draft = page.getByRole('textbox', { name: 'Algorithm', exact: true })
  const step = page.locator('[data-render-step]')
  await expect(scene).toHaveAttribute('data-puzzle', 'minx')
  await expect(step).toHaveText('1 / 3')
  await expect(page.getByRole('checkbox', { name: 'Show hidden faces' })).not.toBeChecked()
  await expect(scene.locator('..')).toHaveCSS('background-color', 'rgb(221, 238, 255)')
  await page.getByRole('button', { name: 'Colors', exact: true }).click()
  await editColor(page, 'F face color', '#123456')
  await page.getByRole('button', { name: 'Top', exact: true }).click()
  await draft.fill("R++ U'")
  await expect(page).toHaveURL('/en/playground/render/?utm_source=test')
  await page.reload()
  await expect(step).toHaveText('1 / 3')
  await expect(scene).toHaveAttribute('data-view', 'top')
  await expect(draft).toHaveValue("R++ U'")
  await page.getByRole('button', { name: 'Colors', exact: true }).click()
  await page.getByRole('button', { name: 'F face color', exact: true }).click()
  await expect(page.getByRole('dialog', { name: 'F face color', exact: true }).getByRole('textbox', { name: 'HEX' })).toHaveValue('#123456')
  await page.keyboard.press('Escape')
  const workbenches = page.getByRole('button', { name: 'Playground', exact: true })
  await workbenches.click()
  await page.getByRole('menuitem', { name: 'Scramble Generator', exact: true }).click()
  await expect(page.locator('#event-net svg')).toBeVisible()
  await workbenches.click()
  await page.getByRole('menuitem', { name: 'Puzzle Renderer', exact: true }).click()
  await expect(step).toHaveText('1 / 3')
  await expect(page).toHaveURL('/en/playground/render/')
})

test('a zoomed-out 7×7 camera and adjusted hidden-face distance restore the same projection', async ({ page }) => {
  await useSvgRenderer(page)
  await page.goto('/en/playground/render/')
  const scene = page.getByRole('img', { name: 'Puzzle render preview' })
  await selectPuzzle(page, '777')
  await expect(scene).toHaveAttribute('data-puzzle', '777')
  await page.getByRole('button', { name: 'Hidden-face distance' }).click()
  await page.getByRole('slider', { name: 'L face distance', exact: true }).press('End')
  await page.getByRole('button', { name: 'Orbit', exact: true }).click()

  const bounds = (await scene.boundingBox())!
  const x = bounds.x + bounds.width / 2
  const y = bounds.y + bounds.height / 2
  await page.mouse.move(x, y)
  await page.mouse.down()
  await page.mouse.move(x + bounds.height * 0.14, y + bounds.height * 0.04, { steps: 6 })
  await page.mouse.up()
  await page.mouse.move(x, y)
  await page.mouse.wheel(0, 400)
  await expect(page).toHaveURL('/en/playground/render/')

  await expect.poll(async () => page.evaluate(() => {
    const prefs = JSON.parse(localStorage.getItem('cubegin.render-workbench.v1') ?? '{}')
    const orbit = new URLSearchParams(prefs.current).get('orbit')
    return orbit ? Math.hypot(...orbit.split(',').map(Number)) : 0
  })).toBeGreaterThan(100)

  const getPath = () => scene.locator('svg path').first().getAttribute('d')
  const before = (await getPath())!.match(/-?\d+(?:\.\d+)?/g)!.slice(0, 2).map(Number)
  await page.reload()
  await expect(scene).toHaveAttribute('data-camera', 'free')
  await page.getByRole('button', { name: 'Hidden-face distance' }).click()
  await expect(page.getByRole('slider', { name: 'L face distance', exact: true })).toHaveAttribute('aria-valuenow', '45')
  await expect.poll(async () => {
    const after = (await getPath())!.match(/-?\d+(?:\.\d+)?/g)!.slice(0, 2).map(Number)
    return Math.hypot(after[0]! - before[0]!, after[1]! - before[1]!)
  }).toBeLessThan(0.15)
})
