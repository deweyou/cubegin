import type { PlayerModel, PlayerTimeline } from '../index.js'
import { createPuzzleScene } from './puzzle-scene.js'
import type { CameraPosition, PuzzlePresentation } from './puzzle-scene.js'
import { renderPuzzles } from './render-workbench.js'

export type PuzzleFrameSource = (step: number, progress: number) => PlayerModel | Promise<PlayerModel>

export function createPuzzleFrames(timeline: PlayerTimeline, source: PuzzleFrameSource) {
  const starts = [0]
  for (const move of timeline.steps) starts.push(starts[starts.length - 1]! + move.durationMs)
  const durationMs = starts[starts.length - 1]!
  const count = timeline.steps.length

  return {
    durationMs,
    timeAtStep(step: number) {
      return starts[Math.max(0, Math.min(count, Math.trunc(step)))] ?? 0
    },
    async frameAt(timeMs: number) {
      if (!Number.isFinite(timeMs)) throw new RangeError('Frame time must be finite')
      if (timeMs <= 0 || count === 0) return { frame: timeline.model, step: 0 }
      if (timeMs >= durationMs) return { frame: await source(count, 0), step: count }
      const step = starts.findIndex(start => start > timeMs) - 1
      return { frame: await source(step, (timeMs - starts[step]!) / timeline.steps[step]!.durationMs), step }
    },
  }
}

export interface PuzzlePlayerCallbacks {
  onCameraChange?: (position: CameraPosition) => void
  onStep?: (step: number) => void
  onPlayingChange?: (playing: boolean) => void
  onError?: (error: unknown) => void
}

export function createPuzzlePlayer(host: HTMLElement, callbacks: PuzzlePlayerCallbacks = {}) {
  const scene = createPuzzleScene(host, undefined, callbacks.onCameraChange)
  let frames: ReturnType<typeof createPuzzleFrames> | undefined
  let playing = false
  let animation = 0
  let revision = 0
  let sequence = 0
  let time = 0
  let drawing = false
  let pending: {
    frames: NonNullable<typeof frames>
    time: number
    revision: number
    sequence: number
    settle: (painted: boolean) => void
  } | undefined

  function setPlaying(value: boolean) {
    if (playing === value) return
    playing = value
    callbacks.onPlayingChange?.(value)
  }

  function pause() {
    cancelAnimationFrame(animation)
    revision++
    pending?.settle(false)
    pending = undefined
    setPlaying(false)
  }

  async function paintPending() {
    drawing = true
    try {
      while (pending) {
        const request = pending
        pending = undefined
        const isCurrent = () => request.revision === revision && (playing || request.sequence === sequence)
        let painted = false
        try {
          const { frame, step } = await request.frames.frameAt(request.time)
          if (isCurrent()) {
            scene.pose(frame)
            time = request.time
            painted = true
            callbacks.onStep?.(step)
          }
        } catch (error) {
          if (isCurrent()) {
            pause()
            callbacks.onError?.(error)
          }
        } finally {
          request.settle(painted)
        }
      }
    } finally {
      drawing = false
    }
  }

  function draw(target: number) {
    const current = frames
    if (!current) return Promise.resolve(false)
    return new Promise<boolean>(settle => {
      pending?.settle(false)
      pending = { frames: current, time: target, revision, sequence: ++sequence, settle }
      if (!drawing) void paintPending()
    })
  }

  function load(timeline: PlayerTimeline, source: PuzzleFrameSource, options: Partial<PuzzlePresentation> = {}) {
    const preset = renderPuzzles.find(puzzle => puzzle.id === timeline.eventId)
    if (!preset) throw new RangeError(`No render preset for ${timeline.eventId}`)
    pause()
    const faces = scene.load(timeline.model, preset)
    const view = options.view ?? preset.views[0]
    scene.present({
      view, camera: 'fixed', hidden: true, distances: { ...preset.distances },
      topFromApex: preset.topFromApex, foldWidth: preset.foldWidth, hiddenFaceRing: preset.hiddenFaceRing,
      showLowerLayers: preset.canShowLowerLayers, cameraOrbit: preset.cameraOrbits[view] ?? preset.cameraOrbits.perspective,
      ...options,
    }, true)
    frames = createPuzzleFrames(timeline, source)
    time = 0
    callbacks.onStep?.(0)
    return faces
  }

  function seek(step: number) {
    pause()
    return draw(frames?.timeAtStep(step) ?? 0)
  }

  function play() {
    const end = frames?.durationMs ?? 0
    if (playing || !end) return
    const from = time >= end ? 0 : time
    let started: number | undefined
    let lastDraw = -Infinity
    function tick(now: number) {
      started ??= now
      const target = Math.min(end, from + now - started)
      if (now - lastDraw >= 30 || target === end) {
        lastDraw = now
        void draw(target)
      }
      if (target < end) animation = requestAnimationFrame(tick)
      else setPlaying(false)
    }
    setPlaying(true)
    animation = requestAnimationFrame(tick)
  }

  return {
    scene, load, seek, play, pause,
    dispose() {
      pause()
      frames = undefined
      scene.dispose()
    },
  }
}
