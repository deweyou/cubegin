<script setup lang="ts">
import { Check, ChevronDown, ImageDown, Pause, Play, RotateCcw, SkipBack, SkipForward, Video } from '@lucide/vue'
import type { PlayerTimeline } from 'cubegin'
import type { AsyncEngine } from 'cubegin/worker'
import { playgroundNames } from '#shared/utils/site-seo'
import type { SiteLanguage } from '#shared/utils/site-seo'
import PlaygroundSelect from '~/components/PlaygroundSelect.vue'
import PuzzleEventIcon from '~/components/PuzzleEventIcon.vue'
import { Button } from '~/components/ui/button'
import { Card } from '~/components/ui/card'
import { Checkbox } from '~/components/ui/checkbox'
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '~/components/ui/collapsible'
import { ColorPicker } from '~/components/ui/color-picker'
import { Label } from '~/components/ui/label'
import { SelectGroup, SelectItem, SelectLabel } from '~/components/ui/select'
import { Slider } from '~/components/ui/slider'
import { Textarea } from '~/components/ui/textarea'
import { eventLabel, exampleAlgorithm } from '~/lib/playground'
import { canRecordPuzzle, downloadCanvas, downloadFile, encodePng, recordPuzzle } from '~/lib/puzzle-download'
import {
  createPuzzleFrames, createPuzzlePlayer, createPuzzleScene, dimmedStickerColor, isDiagramView, puzzleAppearance, renderPuzzles,
} from 'cubegin/render'
import type { CameraMode, CameraPosition, FaceAppearance, PuzzleView, StickerVisibility } from 'cubegin/render'
import { readRenderQuery, renderQuery } from '~/lib/render-query'
import type { AppearanceSettings } from '~/lib/render-query'
import { readWorkbenchStorage, renderStorageKey, takeWorkbenchLink, writeWorkbenchStorage } from '~/lib/workbench-storage'

const props = defineProps<{ engine?: AsyncEngine, language: SiteLanguage }>()
const t = (zh: string, en: string) => props.language === 'en' ? en : zh
const cameraOptions = computed(() => [
  { id: 'fixed', label: t('固定', 'Fixed'), hint: t('使用默认角度', 'Use the default angle') },
  { id: 'free', label: t('拖动', 'Orbit'), hint: t('拖动旋转，滚轮或双指缩放', 'Drag to orbit, scroll or pinch to zoom') },
  { id: 'spin', label: t('自动旋转', 'Spin'), hint: t('镜头自动绕魔方旋转', 'Rotate the camera around the puzzle') },
] as const)
const viewLabels = computed(() => ({
  perspective: t('透视', 'Perspective'), top: t('俯视', 'Top'), diagram: t('示意图', 'Diagram'),
  face: t('正视', 'Face-on'),
  corner: t('角朝前', 'Corner in front'), edge: t('棱朝前', 'Edge in front'),
}))
const puzzleGroups = [
  { id: 'cubes', label: t('正阶魔方', 'Cubes'), puzzles: renderPuzzles.slice(0, 6) },
  { id: 'other', label: t('异形魔方', 'Other puzzles'), puzzles: renderPuzzles.slice(6) },
]

const router = useRouter()
const host = ref<HTMLElement>()
const event = ref('333')
const configuration = computed(() => renderPuzzles.find(puzzle => puzzle.id === event.value) ?? renderPuzzles[1]!)
const algorithm = ref(exampleAlgorithm(event.value))
const view = ref<PuzzleView>('perspective')
const camera = ref<CameraMode>('fixed')
const hidden = ref(true)
const distancesOpen = ref(false)
const orientationOpen = ref(false)
const colorsOpen = ref(false)
const showLowerLayers = ref(true)
const distances = ref({ ...configuration.value.distances })
const timeline = shallowRef<PlayerTimeline>()
const loadedAlgorithm = ref('')
const step = ref(0)
const busy = ref(false)
const playing = ref(false)
const error = ref('')
const graphicsError = ref(false)
const algorithmChanged = computed(() => timeline.value?.eventId !== event.value || algorithm.value.trim() !== loadedAlgorithm.value)
const flat = computed(() => isDiagramView(view.value))
const canShowHiddenFaces = computed(() => !flat.value && !configuration.value.clockStyle)
const count = computed(() => timeline.value?.steps.length ?? 0)
const canPlay = computed(() => !busy.value && count.value > 0)
const canShowLowerLayers = computed(() => view.value === 'top' && configuration.value.canShowLowerLayers)
const canExport = computed(() => Boolean(timeline.value && !busy.value && !graphicsError.value))
const videoSupported = ref(false)
const exporting = ref<'png' | 'video'>()
const exportProgress = ref(0)
const exportError = ref('')
const backgroundMode = ref<'default' | 'transparent' | 'custom'>('default')
const backgroundColor = ref('#f4f6fa')
const solidBackground = computed(() => backgroundMode.value === 'custom' ? backgroundColor.value : undefined)
const previewBackground = computed(() => {
  if (backgroundMode.value === 'transparent') return 'transparent'
  return solidBackground.value
})

const appearanceByPuzzle = ref<Record<string, AppearanceSettings>>({})
const loadedAppearance = shallowRef<{ event: string, model: ReturnType<typeof puzzleAppearance> }>()
const appearanceModel = computed(() => loadedAppearance.value?.event === event.value ? loadedAppearance.value.model : undefined)
const appearance = computed(() => appearanceByPuzzle.value[event.value])
const unselectedColor = computed({
  get: () => appearance.value?.unselectedColor ?? dimmedStickerColor,
  set: color => { appearanceByPuzzle.value[event.value] = { ...appearance.value, unselectedColor: color } },
})
const orientation = computed(() => {
  const saved = appearance.value?.orientation
  const model = appearanceModel.value
  const selected = saved && model?.orientations.find(option => option.top === saved.top && option.front === saved.front)
  return selected ?? model?.defaultOrientation
})
const palette = computed(() => Object.fromEntries((appearanceModel.value?.faces ?? []).map(face => [
  face.id, appearance.value?.colors?.[face.id] ?? face.color,
])))
const previewFaces = computed(() => Object.fromEntries((appearanceModel.value?.faces ?? []).map(face => {
  const source = orientation.value?.sourceByFace[face.id] ?? face.id
  const preview: FaceAppearance = {
    color: palette.value[source] ?? face.color,
    visibility: appearance.value?.visibility?.[source] ?? 'visible',
  }
  return [face.id, preview]
})))
const stickerOptions = computed(() => [
  { id: 'visible', label: t('显示', 'Show') },
  { id: 'dimmed', label: t('替换色', 'Muted') },
  { id: 'hidden', label: t('隐藏', 'Hide') },
] as const)
const orientationReferences = computed(() => configuration.value.orientationReferences?.[view.value]
  ?? { top: event.value === 'pyram' ? 'D' : 'U', front: 'F' })
const orientationFields = computed(() => {
  const options = appearanceModel.value?.orientations ?? []
  const current = orientation.value
  const { top, front } = orientationReferences.value
  // FTO keeps the CIF/EIF notation labels while reporting the colors in the selected grip.
  const topName = event.value === 'fto' ? 'U' : top
  const topLabel = event.value === 'pyram' ? t('底面 (D)', 'Base (D)') : t('顶面', 'Top') + ' (' + topName + ')'
  const selectedTop = current?.sourceByFace[top] ?? ''
  return [
    { id: 'top', label: topLabel,
      value: selectedTop, choices: [...new Set(options.map(option => option.sourceByFace[top]!))] },
    { id: 'front', label: t('前面', 'Front') + ' (' + front + ')', value: current?.sourceByFace[front] ?? '',
      choices: options.filter(option => option.sourceByFace[top] === selectedTop).map(option => option.sourceByFace[front]!) },
  ] as const
})

let player: ReturnType<typeof createPuzzlePlayer> | undefined
let generation = 0
let exportController: AbortController | undefined
const orbit = shallowRef<CameraPosition>()
const restoring = ref(true)
const renderLinkKeys = [
  'event', 'alg', 'draft', 'view', 'camera', 'step', 'hidden', 'lower', 'distances', 'appearance', 'background', 'orbit',
]

watch([previewFaces, unselectedColor], ([faces, color]) => {
  if (appearanceModel.value) player?.scene.setFaceAppearance(faces, color)
}, { flush: 'sync' })

function changeOrientation(field: 'top' | 'front', face: string) {
  const current = orientation.value
  if (!current) return
  const { top: topReference, front: frontReference } = orientationReferences.value
  const top = field === 'top' ? face : current.sourceByFace[topReference]
  const front = field === 'front' ? face : current.sourceByFace[frontReference]
  const options = appearanceModel.value?.orientations.filter(option => option.sourceByFace[topReference] === top) ?? []
  const next = options.find(option => option.sourceByFace[frontReference] === front) ?? options[0]
  if (next) appearanceByPuzzle.value[event.value] = { ...appearance.value, orientation: { top: next.top, front: next.front } }
}

function changeFaceColor(face: string, color: string) {
  const source = orientation.value?.sourceByFace[face] ?? face
  appearanceByPuzzle.value[event.value] = { ...appearance.value, colors: { ...appearance.value?.colors, [source]: color } }
}

function changeStickerVisibility(face: string, visibility: StickerVisibility) {
  const source = orientation.value?.sourceByFace[face] ?? face
  appearanceByPuzzle.value[event.value] = { ...appearance.value, visibility: { ...appearance.value?.visibility, [source]: visibility } }
}

function swatchColor(face: string) {
  const preview = previewFaces.value[face]
  if (preview?.visibility === 'hidden') return 'transparent'
  if (preview?.visibility === 'dimmed') return unselectedColor.value
  return preview?.color
}

function resetFaceColors() {
  appearanceByPuzzle.value[event.value] = { orientation: appearance.value?.orientation }
}

function presentation() {
  return {
    view: view.value, camera: camera.value, hidden: hidden.value, distances: distances.value,
    topFromApex: configuration.value.topFromApex, foldWidth: configuration.value.foldWidth,
    showLowerLayers: configuration.value.canShowLowerLayers && showLowerLayers.value,
    hiddenFaceRing: configuration.value.hiddenFaceRing,
    cameraOrbit: configuration.value.cameraOrbits[view.value] ?? configuration.value.cameraOrbits.perspective,
  }
}

function refreshScene(reset = false) {
  player?.scene.present(presentation(), reset)
}

function changeView(next: PuzzleView) {
  if (view.value === next) return
  view.value = next
  orbit.value = undefined
  if (isDiagramView(next)) camera.value = 'fixed'
  refreshScene()
}

function changeCamera(next: CameraMode) {
  if (flat.value && next !== 'fixed') return
  camera.value = next
  if (next === 'fixed') orbit.value = undefined
  refreshScene()
  if (next === 'free') orbit.value = player?.scene.perspectivePosition()
}

function setDistance(face: string, distance: number) {
  distances.value[face] = distance
  refreshScene()
}

function resetDistances() {
  distances.value = { ...configuration.value.distances }
  refreshScene()
}

async function load(moves = algorithm.value.trim(), initialStep = 0) {
  const engine = props.engine
  const viewer = player
  if (!engine || !viewer) return
  viewer.pause()
  const requested = ++generation
  const puzzle = event.value
  busy.value = true
  error.value = ''
  try {
    const next = await engine.playerTimeline(puzzle, moves)
    if (requested !== generation) return
    const faces = viewer.load(next, (completed, progress) => engine.playerFrame(puzzle, moves, completed, progress), presentation())
    loadedAlgorithm.value = moves
    timeline.value = next
    loadedAppearance.value = { event: puzzle, model: puzzleAppearance(puzzle, faces) }
    if (camera.value === 'free' && orbit.value) viewer.scene.setPerspectivePosition(orbit.value)
    if (initialStep) await viewer.seek(initialStep)
  } catch (failure) {
    if (requested !== generation) return
    error.value = failure instanceof Error ? failure.message : String(failure)
    if (timeline.value?.eventId !== puzzle) timeline.value = undefined
  } finally {
    if (requested === generation) busy.value = false
  }
}

function changePuzzle(next: string) {
  if (event.value === next) return
  event.value = next
  algorithm.value = exampleAlgorithm(event.value)
  view.value = configuration.value.views[0]
  camera.value = 'fixed'
  orbit.value = undefined
  distances.value = { ...configuration.value.distances }
  void load()
}

function seek(move: number) {
  void player?.seek(move)
}

function togglePlayback() {
  if (playing.value) player?.pause()
  else player?.play()
}

async function restoreSettings() {
  const stored = readWorkbenchStorage(renderStorageKey)
  for (const puzzle of renderPuzzles) {
    const appearance = stored[puzzle.id]
    if (appearance) {
      appearanceByPuzzle.value[puzzle.id] = readRenderQuery(new URLSearchParams({ appearance })).appearance
    }
  }
  const link = takeWorkbenchLink(router, renderLinkKeys)
  const settings = readRenderQuery(link ?? new URLSearchParams(stored.current))
  event.value = settings.event
  algorithm.value = settings.draft
  view.value = settings.view
  camera.value = settings.camera
  hidden.value = settings.hidden
  showLowerLayers.value = settings.showLowerLayers
  distances.value = settings.distances
  appearanceByPuzzle.value[settings.event] = settings.appearance
  backgroundMode.value = settings.backgroundMode
  backgroundColor.value = settings.backgroundColor
  orbit.value = settings.orbit
  try {
    await load(settings.algorithm, settings.step)
  } finally {
    restoring.value = false
  }
}

const currentSettings = computed(() => renderQuery({
  event: event.value, algorithm: timeline.value?.eventId === event.value ? loadedAlgorithm.value : exampleAlgorithm(event.value),
  draft: algorithm.value, view: view.value, camera: camera.value, step: step.value,
  hidden: hidden.value, showLowerLayers: showLowerLayers.value, distances: distances.value,
  appearance: appearance.value ?? {}, backgroundMode: backgroundMode.value, backgroundColor: backgroundColor.value,
  orbit: orbit.value,
}).toString())

watch([currentSettings, busy, restoring], ([settings]) => {
  if (busy.value || restoring.value) return
  const appearances = Object.fromEntries(Object.entries(appearanceByPuzzle.value).map(([id, style]) => {
    const { orientation, colors, visibility, unselectedColor } = style
    return [id, JSON.stringify({ ...orientation, colors, visibility, muted: unselectedColor })]
  }))
  writeWorkbenchStorage(renderStorageKey, { current: settings, ...appearances })
}, { flush: 'post' })

async function exportRender(kind: 'png' | 'video') {
  const preview = player?.scene
  const current = timeline.value
  const engine = props.engine
  const width = host.value?.clientWidth ?? 0
  const height = host.value?.clientHeight ?? 0
  if (!canExport.value || exporting.value || !preview || !current || !engine || !width || !height) return

  const controller = new AbortController()
  exportController = controller
  const { signal } = controller
  const filename = `cubegin-${current.eventId}-${view.value}`
  const imageStep = step.value
  const stage = host.value?.parentElement
  const exportBackground = solidBackground.value
  exporting.value = kind
  exportProgress.value = 0
  exportError.value = ''
  try {
    if (kind === 'png') {
      const output = downloadCanvas(1400, 1400)
      await preview.paintTo(output, exportBackground)
      const file = await encodePng(output.canvas)
      if (!signal.aborted) downloadFile(file, `${filename}-${imageStep}.png`)
      return
    }

    const moves = loadedAlgorithm.value
    const frames = createPuzzleFrames(current, (completed, progress) =>
      engine.playerFrame(current.eventId, moves, completed, progress))
    const duration = frames.durationMs
    if (!duration || !videoSupported.value) return
    const settings = { ...presentation(), camera: 'fixed' as const, distances: { ...distances.value } }
    const position = preview.perspectivePosition()
    const scale = 960 / Math.max(width, height)
    const output = downloadCanvas(Math.max(2, 2 * Math.round(width * scale / 2)), Math.max(2, 2 * Math.round(height * scale / 2)))
    const source = document.createElement('div')
    source.setAttribute('aria-hidden', 'true')
    Object.assign(source.style, {
      position: 'fixed', inset: '0 auto auto 0', visibility: 'hidden',
      width: `${output.canvas.width}px`, height: `${output.canvas.height}px`,
    })
    document.body.append(source)
    let recordingScene: ReturnType<typeof createPuzzleScene> | undefined
    try {
      recordingScene = createPuzzleScene(source, 1)
      recordingScene.load(current.model, configuration.value)
      recordingScene.setFaceAppearance(previewFaces.value, unselectedColor.value)
      recordingScene.present(settings, true)
      recordingScene.setPerspectivePosition(position)
      const recorderScene = recordingScene
      const background = stage && getComputedStyle(stage).backgroundColor
      const backdrop = exportBackground ?? (background && background !== 'rgba(0, 0, 0, 0)' ? background : '#f4f6fa')
      await recorderScene.paintTo(output, backdrop)
      signal.throwIfAborted()
      let lastTime = 0
      const { file, extension } = await recordPuzzle(output.canvas, duration, async time => {
        if (time !== lastTime) {
          const { frame } = await frames.frameAt(time)
          signal.throwIfAborted()
          recorderScene.pose(frame)
          lastTime = time
        }
        await recorderScene.paintTo(output, backdrop)
        exportProgress.value = Math.round(time / duration * 100)
      }, signal)
      downloadFile(file, `${filename}.${extension}`)
    } finally {
      recordingScene?.dispose()
      source.remove()
    }
  } catch {
    if (!signal.aborted) exportError.value = t('导出失败，请重试。', 'Export failed. Try again.')
  } finally {
    exporting.value = undefined
    exportController = undefined
  }
}

onMounted(() => {
  videoSupported.value = canRecordPuzzle()
  if (!host.value) return
  try {
    player = createPuzzlePlayer(host.value, {
      onCameraChange: position => { orbit.value = position },
      onStep: next => { step.value = next },
      onPlayingChange: next => { playing.value = next },
      onError: failure => { error.value = failure instanceof Error ? failure.message : String(failure) },
    })
    if (props.engine) void restoreSettings()
  } catch {
    graphicsError.value = true
  }
})
watch(() => props.engine, engine => {
  if (engine && player) void restoreSettings()
})
onBeforeUnmount(() => {
  exportController?.abort()
  generation++
  player?.dispose()
  player = undefined
})
</script>

<template>
  <section class="workbench-grid" :aria-label="playgroundNames.renderPlayground[language]">
    <div class="grid min-w-0 gap-3">
      <div class="workbench-stage"
        :style="{ backgroundColor: previewBackground }">
        <div ref="host" class="puzzle-scene absolute inset-0 overflow-hidden" role="img"
          :aria-label="t('魔方渲染预览', 'Puzzle render preview')" :data-puzzle="timeline?.eventId" />
        <p v-if="graphicsError" class="absolute inset-0 grid place-items-center bg-background/80 text-sm text-destructive" role="alert">
          {{ t('无法初始化渲染器', 'Could not initialize the renderer') }}
        </p>
        <p v-else-if="busy || !engine" class="absolute inset-0 grid place-items-center bg-background/80 text-sm text-muted-foreground" role="status">
          {{ t('正在加载魔方…', 'Loading puzzle…') }}
        </p>
      </div>

      <div class="flex min-w-0 items-center gap-3" role="group" :aria-label="t('回放控制', 'Playback controls')">
        <div class="flex shrink-0 items-center gap-1">
          <Button type="button" size="icon" variant="secondary" :disabled="!canPlay || step === 0"
            :aria-label="t('上一步', 'Previous move')" @click="seek(step - 1)"><SkipBack aria-hidden="true" /></Button>
          <Button type="button" size="icon" :disabled="!canPlay"
            :aria-label="playing ? t('暂停', 'Pause') : t('播放', 'Play')" @click="togglePlayback">
            <Pause v-if="playing" aria-hidden="true" /><Play v-else aria-hidden="true" />
          </Button>
          <Button type="button" size="icon" variant="secondary" :disabled="!canPlay || step === count"
            :aria-label="t('下一步', 'Next move')" @click="seek(step + 1)"><SkipForward aria-hidden="true" /></Button>
          <Button type="button" size="icon" variant="secondary" :disabled="!canPlay"
            :aria-label="t('回到起点', 'Restart')" @click="seek(0)"><RotateCcw aria-hidden="true" /></Button>
        </div>
        <Slider :max="Math.max(1, count)" :model-value="[step]" :disabled="!canPlay" class="min-w-0 flex-1 py-3"
          :label="t('回放步数', 'Playback step')" @update:model-value="seek($event?.[0] ?? step)" />
        <output class="min-w-10 shrink-0 text-end text-sm whitespace-nowrap text-muted-foreground tabular-nums" data-render-step>{{ step }} / {{ count }}</output>
      </div>
    </div>

    <aside class="min-w-0" :aria-label="t('渲染设置', 'Render settings')">
      <Card class="workbench-settings gap-4 rounded-2xl border-0 p-5">
        <div class="grid grid-cols-[auto_minmax(0,1fr)] items-center gap-x-5 gap-y-3">
          <span id="render-view-label" class="text-sm font-medium text-muted-foreground">{{ t('视图', 'View') }}</span>
          <div class="flex flex-wrap gap-1 rounded-lg bg-secondary p-1" role="group" aria-labelledby="render-view-label">
            <Button v-for="option in configuration.views" :key="option" type="button" size="sm"
              :variant="view === option ? 'outline' : 'ghost'" :aria-pressed="view === option"
              class="flex-auto border border-transparent px-2 text-xs aria-pressed:border-border"
              @click="changeView(option)">{{ viewLabels[option] }}</Button>
          </div>
          <span id="render-camera-label" class="text-sm font-medium text-muted-foreground">{{ t('视角', 'Camera') }}</span>
          <div class="flex flex-wrap gap-1 rounded-lg bg-secondary p-1" role="group" aria-labelledby="render-camera-label"
            :title="flat ? t('当前视图使用固定镜头', 'The current view uses a fixed camera') : undefined">
            <Button v-for="option in cameraOptions" :key="option.id" type="button" size="sm"
              :variant="camera === option.id ? 'outline' : 'ghost'" :aria-pressed="camera === option.id"
              class="flex-auto border border-transparent px-2 text-xs aria-pressed:border-border"
              :title="option.hint" :disabled="flat && option.id !== 'fixed'"
              @click="changeCamera(option.id)">{{ option.label }}</Button>
          </div>
        </div>

        <section class="border-t border-border pt-4">
          <h2 class="sr-only">{{ t('魔方与公式', 'Puzzle and algorithm') }}</h2>
          <div class="grid gap-4">
            <PlaygroundSelect id="render-puzzle" :label="t('魔方', 'Puzzle')" :model-value="event" hide-label
              @update:model-value="changePuzzle">
              <template #value>
                <span class="flex items-center gap-2">
                  <PuzzleEventIcon :event="event" />{{ eventLabel(event, language === 'en') }}
                </span>
              </template>
              <SelectGroup v-for="group in puzzleGroups" :key="group.id">
                <SelectLabel>{{ group.label }}</SelectLabel>
                <SelectItem v-for="puzzle in group.puzzles" :key="puzzle.id" :value="puzzle.id">
                  <PuzzleEventIcon :event="puzzle.id" />{{ eventLabel(puzzle.id, language === 'en') }}
                </SelectItem>
              </SelectGroup>
            </PlaygroundSelect>

            <form class="grid gap-2" @submit.prevent="load()">
              <div class="relative">
                <Textarea id="render-algorithm" v-model="algorithm" rows="2" spellcheck="false"
                  :aria-label="t('公式', 'Algorithm')" :placeholder="t('输入公式', 'Enter an algorithm')"
                  class="resize-y bg-background pr-11 font-mono focus-visible:ring-0" />
                <Button v-if="algorithmChanged && engine && !busy && !graphicsError" type="submit" variant="secondary" size="icon-xs"
                  class="absolute right-3 bottom-2"
                  :aria-label="t('应用公式', 'Apply algorithm')" :title="t('应用公式', 'Apply algorithm')">
                  <Check aria-hidden="true" />
                </Button>
              </div>
              <p v-if="error" class="text-sm break-words text-destructive" role="alert">{{ error }}</p>
            </form>
          </div>
        </section>

        <section v-if="canShowLowerLayers || canShowHiddenFaces" class="grid gap-4 border-t border-border pt-4">
          <h2 class="sr-only">{{ t('显示设置', 'Display settings') }}</h2>
          <div v-if="canShowLowerLayers" class="flex items-center justify-between gap-2 text-muted-foreground">
            <Label for="render-lower-layers">{{ t('显示下层', 'Show lower layers') }}</Label>
            <Checkbox id="render-lower-layers" :model-value="showLowerLayers"
              @update:model-value="showLowerLayers = $event === true; refreshScene()" />
          </div>
          <div v-if="canShowHiddenFaces" class="grid gap-1 text-muted-foreground">
            <div class="flex min-h-9 items-center justify-between gap-2">
              <Label for="render-hidden-faces">{{ t('显示隐藏面', 'Show hidden faces') }}</Label>
              <Checkbox id="render-hidden-faces" :model-value="hidden"
                @update:model-value="hidden = $event === true; refreshScene()" />
            </div>
            <Collapsible v-if="hidden" v-model:open="distancesOpen">
              <div class="relative -mx-2">
                <CollapsibleTrigger as-child>
                  <Button type="button" variant="ghost" class="group w-full justify-between px-2 has-[>svg]:px-2">
                    {{ t('隐藏面距离', 'Hidden-face distance') }}
                    <ChevronDown class="text-muted-foreground group-data-[state=open]:rotate-180" aria-hidden="true" />
                  </Button>
                </CollapsibleTrigger>
                <Button v-if="distancesOpen" type="button" variant="ghost" size="icon-sm"
                  class="absolute top-1/2 right-7 -translate-y-1/2"
                  :aria-label="t('重置', 'Reset')" :title="t('重置隐藏面距离', 'Reset hidden-face distances')" @click="resetDistances">
                  <RotateCcw aria-hidden="true" />
                </Button>
              </div>
              <CollapsibleContent class="grid gap-1 px-2 pt-2">
                <div v-for="(distance, face) in distances" :key="face" class="grid grid-cols-[1.75rem_minmax(0,1fr)_2.25rem] items-center gap-2 text-sm">
                  <span>{{ face === 'all' ? t('全部', 'All') : face }}</span>
                  <Slider :max="configuration.maxDistance ?? 45" :model-value="[distance]" class="py-2"
                    :label="face === 'all' ? t('全部隐藏面距离', 'All hidden-face distances') : t(face + ' 面距离', face + ' face distance')"
                    @update:model-value="setDistance(face, $event?.[0] ?? distance)" />
                  <span class="text-end text-muted-foreground tabular-nums">{{ distance }}%</span>
                </div>
              </CollapsibleContent>
            </Collapsible>
          </div>
        </section>

        <section class="grid gap-1 border-t border-border pt-3 text-muted-foreground">
          <h2 class="sr-only">{{ t('外观', 'Appearance') }}</h2>
          <Collapsible v-if="orientation" v-model:open="orientationOpen">
            <CollapsibleTrigger as-child>
              <Button type="button" variant="ghost" class="group -mx-2 w-[calc(100%+1rem)] justify-between px-2 has-[>svg]:px-2">
                {{ t('朝向', 'Orientation') }}
                <span class="ml-auto flex gap-1" aria-hidden="true">
                  <span v-for="field in orientationFields" :key="field.id" class="size-3 rounded-full border border-border"
                    :style="{ backgroundColor: palette[field.value] }" />
                </span>
                <ChevronDown class="group-data-[state=open]:rotate-180" aria-hidden="true" />
              </Button>
            </CollapsibleTrigger>
            <CollapsibleContent class="grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 py-2">
              <PlaygroundSelect v-for="field in orientationFields" :id="'render-orientation-' + field.id" :key="field.id"
                class="col-span-2 grid-cols-subgrid items-center gap-x-4"
                :label="field.label" :model-value="field.value" @update:model-value="changeOrientation(field.id, $event)">
                <template #value>
                  <span class="flex items-center gap-2">
                    <span class="size-3.5 shrink-0 rounded-full border border-border" :style="{ backgroundColor: palette[field.value] }" aria-hidden="true" />
                    {{ field.value }}
                  </span>
                </template>
                <SelectItem v-for="face in field.choices" :key="face" :value="face">
                  <span class="size-3.5 shrink-0 rounded-full border border-border" :style="{ backgroundColor: palette[face] }" aria-hidden="true" />
                  {{ face }}
                </SelectItem>
              </PlaygroundSelect>
            </CollapsibleContent>
          </Collapsible>

          <Collapsible v-if="appearanceModel?.faces.length" v-model:open="colorsOpen">
            <div class="relative -mx-2">
              <CollapsibleTrigger as-child>
                <Button type="button" variant="ghost" class="group w-full justify-between px-2 has-[>svg]:px-2">
                  {{ t('配色', 'Colors') }}
                  <span v-if="!colorsOpen" class="ml-auto flex -space-x-1" aria-hidden="true">
                    <span v-for="face in appearanceModel.faces" :key="face.id" class="size-3 rounded-full border border-border"
                      :class="{ 'border-dashed': previewFaces[face.id]?.visibility === 'hidden' }"
                      :style="{ backgroundColor: swatchColor(face.id) }" />
                  </span>
                  <ChevronDown class="group-data-[state=open]:rotate-180" aria-hidden="true" />
                </Button>
              </CollapsibleTrigger>
              <Button v-if="colorsOpen" type="button" size="icon-sm" variant="ghost" class="absolute top-1/2 right-7 -translate-y-1/2"
                :disabled="!appearance?.colors && !appearance?.visibility && !appearance?.unselectedColor"
                :aria-label="t('重置配色', 'Reset colors')"
                :title="t('重置配色', 'Reset colors')" @click="resetFaceColors"><RotateCcw aria-hidden="true" /></Button>
            </div>
            <CollapsibleContent class="grid grid-cols-3 gap-2 pt-1 pb-2">
              <div v-for="face in appearanceModel.faces" :key="face.id"
                class="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-0.5 rounded-md border border-border bg-background pr-1.5">
                <ColorPicker :short-label="face.id" embedded
                  :label="t(face.id + ' 面颜色', face.id + ' face color')" :hue-label="t('色相', 'Hue')"
                  :model-value="previewFaces[face.id]?.color ?? face.color" :swatch-color="swatchColor(face.id)"
                  @update:model-value="changeFaceColor(face.id, $event)">
                  <template #options>
                    <div class="grid grid-cols-3 gap-1 rounded-lg bg-secondary p-1" role="group" :aria-label="t('贴纸显示', 'Sticker visibility')">
                      <Button v-for="option in stickerOptions" :key="option.id" type="button" size="xs"
                        :variant="previewFaces[face.id]?.visibility === option.id ? 'outline' : 'ghost'"
                        :aria-pressed="previewFaces[face.id]?.visibility === option.id"
                        class="px-1" @click="changeStickerVisibility(face.id, option.id)">{{ option.label }}</Button>
                    </div>
                  </template>
                </ColorPicker>
                <Checkbox :model-value="previewFaces[face.id]?.visibility === 'visible'"
                  :aria-label="t('保留 ' + face.id + ' 面颜色', 'Keep ' + face.id + ' face color')"
                  @update:model-value="changeStickerVisibility(face.id, $event === true ? 'visible' : 'dimmed')" />
              </div>
              <div class="col-span-full flex items-center justify-between gap-2 pt-1 text-sm font-medium">
                <span>{{ t('未选中颜色', 'Unselected color') }}</span>
                <ColorPicker v-model="unselectedColor" :label="t('未选中颜色', 'Unselected color')" :hue-label="t('色相', 'Hue')" />
              </div>
            </CollapsibleContent>
          </Collapsible>
          <div class="flex min-w-0 items-center justify-between gap-3 py-1 text-sm font-medium">
            <span>{{ t('背景', 'Background') }}</span>
            <div class="flex min-w-0 items-center gap-2">
              <ColorPicker v-if="backgroundMode === 'custom'" v-model="backgroundColor"
                :label="t('背景颜色', 'Background color')" :hue-label="t('色相', 'Hue')" />
              <PlaygroundSelect id="render-background-mode" v-model="backgroundMode" :label="t('背景', 'Background')" hide-label>
                <SelectItem value="default">{{ t('默认', 'Default') }}</SelectItem>
                <SelectItem value="transparent">{{ t('透明', 'Transparent') }}</SelectItem>
                <SelectItem value="custom">{{ t('自定义', 'Custom') }}</SelectItem>
              </PlaygroundSelect>
            </div>
          </div>
        </section>

        <section class="grid gap-3 border-t border-border pt-4">
          <div class="flex items-center justify-between gap-3">
            <h2 class="text-sm font-medium text-muted-foreground">{{ t('导出', 'Export') }}</h2>
            <div class="flex gap-2">
              <Button type="button" variant="secondary" size="icon-sm" :disabled="!canExport || Boolean(exporting)"
                :aria-label="t('下载 PNG', 'Download PNG')" :title="t('下载 PNG', 'Download PNG')"
                @click="exportRender('png')"><ImageDown aria-hidden="true" /></Button>
              <Button type="button" variant="secondary" size="icon-sm" :disabled="!canExport || !count || !videoSupported || Boolean(exporting)"
                :aria-label="t('下载视频', 'Download video')" :title="t('下载视频', 'Download video')"
                @click="exportRender('video')"><Video aria-hidden="true" /></Button>
            </div>
          </div>
          <div v-if="exporting === 'video'" class="flex items-center justify-between gap-2 text-sm">
            <span role="status" class="text-muted-foreground">{{ t('正在导出视频', 'Exporting video') }} {{ exportProgress }}%</span>
            <Button type="button" variant="ghost" size="sm" @click="exportController?.abort()">{{ t('取消', 'Cancel') }}</Button>
          </div>
          <p v-else-if="canExport && !videoSupported" class="text-xs text-muted-foreground">
            {{ t('当前浏览器不支持视频导出。', 'Video export is unavailable in this browser.') }}
          </p>
          <p v-if="exportError" role="alert" class="text-sm text-destructive">{{ exportError }}</p>
        </section>
      </Card>
    </aside>
  </section>
</template>

<style scoped>
.puzzle-scene[data-camera="free"] { cursor: grab; }
.puzzle-scene[data-camera="free"]:active { cursor: grabbing; }
</style>
