import { isDiagramView, renderPuzzles } from 'cubegin/render'
import type { CameraMode, PuzzleView, StickerVisibility } from 'cubegin/render'
import { exampleAlgorithm } from './playground'

export interface AppearanceSettings {
  orientation?: { top: string, front: string }
  colors?: Record<string, string>
  visibility?: Record<string, StickerVisibility>
  unselectedColor?: string
}

export interface RenderSettings {
  event: string
  algorithm: string
  draft: string
  view: PuzzleView
  camera: CameraMode
  step: number
  hidden: boolean
  showLowerLayers: boolean
  distances: Record<string, number>
  appearance: AppearanceSettings
  backgroundMode: 'default' | 'transparent' | 'custom'
  backgroundColor: string
  orbit?: { x: number, y: number, z: number }
}

const isHex = (value: unknown): value is string => typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value)
const isFace = (value: unknown): value is string => typeof value === 'string' && /^[A-Z]{1,4}$/.test(value)

function readRecord(value: string | null): Record<string, unknown> {
  if (!value || value.length > 4096) return {}
  try {
    const parsed: unknown = JSON.parse(value)
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) return parsed as Record<string, unknown>
  } catch { /* Ignore invalid query values. */ }
  return {}
}

function faceValues<T>(value: unknown, valid: (item: unknown) => item is T): Record<string, T> {
  if (!value || typeof value !== 'object') return {}
  return Object.fromEntries(Object.entries(value).filter(([face, item]) => isFace(face) && valid(item)))
}

export function readRenderQuery(query: URLSearchParams): RenderSettings {
  const preset = renderPuzzles.find(puzzle => puzzle.id === query.get('event')) ?? renderPuzzles[1]!
  const algorithm = query.get('alg') ?? exampleAlgorithm(preset.id)
  const requestedView = query.get('view') as PuzzleView
  const view = preset.views.includes(requestedView) ? requestedView : preset.views[0]
  const requestedCamera = query.get('camera')
  const camera = !isDiagramView(view) && (requestedCamera === 'free' || requestedCamera === 'spin') ? requestedCamera : 'fixed'
  const rawStep = Number(query.get('step'))
  const step = Number.isSafeInteger(rawStep) && rawStep > 0 ? rawStep : 0
  const rawDistances = readRecord(query.get('distances'))
  const distances = Object.fromEntries(Object.entries(preset.distances).map(([face, fallback]) => {
    const value = rawDistances[face]
    return [face, typeof value === 'number' && Number.isFinite(value)
      ? Math.max(0, Math.min(preset.maxDistance ?? 45, value)) : fallback]
  }))
  const style = readRecord(query.get('appearance'))
  const top = style.top
  const front = style.front
  const bg = query.get('background')
  const orbit = camera === 'free' ? query.get('orbit')?.split(',').map(Number) : undefined
  const length = orbit?.length === 3 ? Math.hypot(...orbit) : 0

  return {
    event: preset.id, algorithm, draft: query.get('draft') ?? algorithm, view, camera, step, distances,
    hidden: query.get('hidden') !== '0', showLowerLayers: query.get('lower') !== '0',
    appearance: {
      orientation: isFace(top) && isFace(front) ? { top, front } : undefined,
      colors: faceValues(style.colors, isHex),
      visibility: faceValues(style.visibility, (value): value is StickerVisibility => value === 'dimmed' || value === 'hidden'),
      unselectedColor: isHex(style.muted) ? style.muted : undefined,
    },
    backgroundMode: bg === 'transparent' ? 'transparent' : isHex(bg) ? 'custom' : 'default',
    backgroundColor: isHex(bg) ? bg : '#f4f6fa',
    orbit: orbit && Number.isFinite(length) && length > 0 ? { x: orbit[0]!, y: orbit[1]!, z: orbit[2]! } : undefined,
  }
}

export function renderQuery(settings: RenderSettings) {
  const preset = renderPuzzles.find(puzzle => puzzle.id === settings.event)!
  const query = new URLSearchParams()
  if (settings.event !== '333') query.set('event', settings.event)
  if (settings.algorithm !== exampleAlgorithm(settings.event)) query.set('alg', settings.algorithm)
  if (settings.draft !== settings.algorithm) query.set('draft', settings.draft)
  if (settings.view !== preset.views[0]) query.set('view', settings.view)
  if (settings.camera !== 'fixed') query.set('camera', settings.camera)
  if (settings.step) query.set('step', String(settings.step))
  if (!settings.hidden) query.set('hidden', '0')
  if (!settings.showLowerLayers) query.set('lower', '0')
  if (settings.backgroundMode !== 'default') query.set('background',
    settings.backgroundMode === 'transparent' ? 'transparent' : settings.backgroundColor)
  if (settings.camera === 'free' && settings.orbit) {
    const { x, y, z } = settings.orbit
    query.set('orbit', [x, y, z].map(value => value.toFixed(4)).join(','))
  }
  const distances = Object.fromEntries(Object.entries(settings.distances).filter(([face, distance]) => preset.distances[face] !== distance))
  if (Object.keys(distances).length) query.set('distances', JSON.stringify(distances))
  const { orientation, colors, visibility, unselectedColor } = settings.appearance
  const inactive = Object.fromEntries(Object.entries(visibility ?? {}).filter(([, value]) => value !== 'visible'))
  const style = JSON.stringify({
    ...orientation, colors: colors && Object.keys(colors).length ? colors : undefined,
    visibility: Object.keys(inactive).length ? inactive : undefined, muted: unselectedColor,
  })
  if (style !== '{}') query.set('appearance', style)
  return query
}
