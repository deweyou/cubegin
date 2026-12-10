<script setup lang="ts">
import { Check, Copy, Link2 } from '@lucide/vue'
import type { EventInfo, EventSnapshot, TrainingOptions } from 'cubegin'
import type { AsyncEngine, WorkerClient } from 'cubegin/worker'
import { playgroundNames } from '#shared/utils/site-seo'
import type { SiteLanguage } from '#shared/utils/site-seo'
import PuzzleEventIcon from '~/components/PuzzleEventIcon.vue'
import { Button } from '~/components/ui/button'
import { Card } from '~/components/ui/card'
import { Checkbox } from '~/components/ui/checkbox'
import { Input } from '~/components/ui/input'
import { Label } from '~/components/ui/label'
import { SelectGroup, SelectItem, SelectLabel } from '~/components/ui/select'
import { Tabs, TabsContent, TabsList, TabsTrigger } from '~/components/ui/tabs'
import { Textarea } from '~/components/ui/textarea'
import cfopCases from '~/data/cfop-cases.json'
import { eventLabel, exampleAlgorithm, integerInRange } from '~/lib/playground'
import { readWorkbenchStorage, scrambleStorageKey, takeWorkbenchLink, writeWorkbenchStorage } from '~/lib/workbench-storage'

const props = defineProps<{ language: SiteLanguage }>()
const english = computed(() => props.language === 'en')
const t = (zh: string, en: string) => english.value ? en : zh
const title = computed(() => playgroundNames.playground[props.language])
const description = () => t('生成标准和训练打乱，查看最终状态展开图。', 'Generate standard and training scrambles and view the final state net.')
useSiteSeo('playground', () => props.language, () => title.value, description)

type Mode = 'standard' | 'training'
const router = useRouter()
const mode = ref<Mode>('standard')
const remembered = { standard: '', training: '' }
const scrambleLinkKeys = [
  'mode', 'event', 'puzzle', 'input', 'alg', 'seed', 'count', 'type', 'filter', 'case',
  'natural', 'bottom', 'front', 'generatedSeed', 'generatedCount', 'step', 'speed',
]

function changeMode(value: string | number) {
  if ((value !== 'standard' && value !== 'training') || value === mode.value || !ready.value || busy.value) return
  remembered[mode.value] = stateQuery().toString()
  const query = remembered[value] ? new URLSearchParams(remembered[value]) : configurationQuery(value)
  mode.value = value
  void run(engine => restoreQuery(engine, query))
}

const ready = ref(false)
const busy = ref(false)
const controlsDisabled = computed(() => !ready.value || busy.value)
const error = ref('')
const copied = ref('')
const resultPanel = ref<HTMLElement>()
const multiBlindAlgorithms = shallowRef<string[]>([])
const trainingDetail = ref('')
let client: WorkerClient | undefined
let disposed = false

const events = shallowRef<EventInfo[]>([])
const event = ref('333')
const algorithm = ref(exampleAlgorithm('333'))
const eventSeed = ref<number | string>('')
const blindCount = ref<number | string>(3)

const trainingType = ref('333.pll')
const trainingSeed = ref<number | string>('')
const trainingCatalog = shallowRef<Record<string, Record<string, unknown>>>({})
const trainingTypes = computed(() => Object.entries(trainingCatalog.value).filter(([, item]) => item.kind !== 'official'))
const trainingEvent = computed(() => String(trainingCatalog.value[trainingType.value]?.baseEventId ?? '333'))
const trainingEvents = computed(() => [...new Set(trainingTypes.value.map(([, item]) => String(item.baseEventId)))])
const trainingGroups = computed(() => {
  const groups = new Map<string, string[]>()
  for (const [id, item] of trainingTypes.value) {
    const baseEvent = String(item.baseEventId)
    if (trainingEvent.value !== baseEvent) continue
    const group = `${eventLabel(baseEvent, english.value)} · ${item.categoryId}`
    const entries = groups.get(group) ?? []
    entries.push(id)
    groups.set(group, entries)
  }
  return groups
})
const trainingCases = shallowRef<{ id: string, label: string }[]>([])
const pllLabels = new Map(cfopCases.pll.map(({ id, label }) => [id.replace('pll-', '333.pll.'), label]))
const ollCornerLabels: Record<string, [string, string]> = {
  o: ['顶角已定向', 'Corners oriented'],
  s: ['Sune', 'Sune'],
  as: ['Anti-Sune', 'Anti-Sune'],
  h: ['H 形顶角', 'H corners'],
  pi: ['Pi 形顶角', 'Pi corners'],
  l: ['L 形顶角', 'L corners'],
  t: ['T 形顶角', 'T corners'],
  u: ['U 形顶角', 'U corners'],
}
const ollEdgeLabels: Record<string, [string, string]> = {
  dot: ['点形', 'Dot'],
  line: ['一字形', 'Line'],
  l: ['L 形', 'L shape'],
  cross: ['十字', 'Cross'],
}

function trainingCaseLabel(id: string) {
  const pll = pllLabels.get(id)
  if (pll) return pll
  if (id.startsWith('333.oll.')) {
    const [, , corner = '', edge = ''] = id.split('.')
    const cornerLabel = ollCornerLabels[corner]
    const edgeLabel = ollEdgeLabels[edge]
    if (cornerLabel && edgeLabel) return `${t(...cornerLabel)} · ${t(...edgeLabel)}`
  }
  return id
}
const selectedCases = ref<string[]>([])
const caseSelectionDisabled = true
const natural = ref(false)
const bottomColor = ref<keyof typeof colors | 'default'>('default')
const frontColor = ref<keyof typeof colors | 'auto'>('auto')
const supportsOrientation = computed(() => Boolean(trainingCatalog.value[trainingType.value]?.orientationTarget))
const colors = {
  white: ['白', 'White'], yellow: ['黄', 'Yellow'], red: ['红', 'Red'],
  orange: ['橙', 'Orange'], green: ['绿', 'Green'], blue: ['蓝', 'Blue'],
} as const

const preview = shallowRef<{ event: string, algorithm: string, label: string, snapshot: EventSnapshot }>()
const generatedRun = ref<{ seed: number, count: number }>()

async function showNet(engine: AsyncEngine, event: string, algorithm: string, label: string) {
  const snapshot = await engine.evaluateEvent(event, algorithm)
  if (!disposed) preview.value = { event, algorithm, label, snapshot }
}

const netSvg = computed(() => preview.value?.snapshot.svg.replace(/<svg\b[^>]*>/, tag => {
  if (/\bviewBox=/.test(tag)) return tag
  const width = Number(tag.match(/\bwidth="([\d.]+)"/)?.[1])
  const height = Number(tag.match(/\bheight="([\d.]+)"/)?.[1])
  return width > 0 && height > 0 ? tag.replace(/>$/, ` viewBox="0 0 ${width} ${height}">`) : tag
}) ?? '')
const caseSummary = computed(() => !caseSelectionDisabled && selectedCases.value.length
  ? t(`已选 ${selectedCases.value.length} 项`, `${selectedCases.value.length} selected`)
  : trainingCases.value.length
    ? t('全部案例', 'All cases')
    : t('无需选择案例', 'No cases to select'))

const hasAlgorithmChanges = computed(() => algorithm.value !== preview.value?.algorithm)
const activeMultiBlindIndex = computed(() => multiBlindAlgorithms.value.indexOf(preview.value?.algorithm ?? ''))
const previewLabel = computed(() => activeMultiBlindIndex.value >= 0
  ? multiBlindLabel(activeMultiBlindIndex.value + 1)
  : preview.value?.label)

function multiBlindLabel(index: number) {
  return t(`第 ${index} 个魔方`, `Puzzle ${index}`)
}

function reportError(failure: unknown) {
  if (!disposed) error.value = failure instanceof Error ? failure.message : String(failure)
}

async function run(action: (engine: AsyncEngine) => Promise<void>, reveal = false) {
  if (!client || busy.value) return
  busy.value = true
  error.value = ''
  copied.value = ''
  try {
    await action(client.engine)
    if (reveal && !disposed && matchMedia('(max-width: 879px)').matches) {
      await nextTick()
      resultPanel.value?.scrollIntoView({ block: 'start' })
    }
  } catch (failure) {
    reportError(failure)
  } finally {
    busy.value = false
  }
}

function fieldNumber(value: string | number, min: number, max: number, label: string) {
  try {
    return integerInRange(value, min, max)
  } catch {
    throw new Error(t(`${label}须为 ${min}–${max} 的整数。`, `${label} must be an integer from ${min} to ${max}.`))
  }
}

function seed(value: string | number) {
  return value === '' ? crypto.getRandomValues(new Uint32Array(1))[0]! : fieldNumber(value, 0, 0xffffffff, t('种子', 'Seed'))
}

function standardPreview(engine: AsyncEngine) {
  return showNet(engine, event.value, algorithm.value, eventLabel(event.value, english.value))
}

async function applyStandard(engine: AsyncEngine) {
  await standardPreview(engine)
  generatedRun.value = undefined
  multiBlindAlgorithms.value = []
}

function changeEvent() {
  algorithm.value = exampleAlgorithm(event.value)
  generatedRun.value = undefined
  multiBlindAlgorithms.value = []
  void run(standardPreview)
}

function generateStandard() {
  void run(async engine => {
    const selected = event.value
    const selectedSeed = seed(eventSeed.value)
    const generated = selected === '333mbld'
      ? await engine.generateMultiBlind(selectedSeed, fieldNumber(blindCount.value, 2, 100, t('魔方数量', 'Puzzle count')))
      : [await engine.generateEvent(selected, selectedSeed)]
    const first = generated[0]
    if (!first) throw new Error(t('没有生成打乱。', 'No scramble was generated.'))
    await showNet(engine, selected, first.algorithm, eventLabel(selected, english.value))
    algorithm.value = first.algorithm
    generatedRun.value = { seed: selectedSeed, count: generated.length }
    multiBlindAlgorithms.value = selected === '333mbld' ? generated.map(item => item.algorithm) : []
  }, true)
}

async function loadTrainingCases(engine: AsyncEngine) {
  trainingCases.value = []
  selectedCases.value = []
  const cases = await engine.trainingCases(trainingType.value)
  trainingCases.value = cases.map(({ id }) => ({ id, label: trainingCaseLabel(id) }))
}

function changeTrainingEvent(value: string) {
  if (value === trainingEvent.value) return
  const first = trainingTypes.value.find(([, item]) => item.baseEventId === value)?.[0]
  if (!first) return
  trainingType.value = first
  void run(loadTrainingCases)
}

function generateTraining() {
  void run(async engine => {
    const options: TrainingOptions = {}
    if (!caseSelectionDisabled && selectedCases.value.length) options.enabled_case_ids = [...selectedCases.value]
    if (trainingCases.value.length) options.natural = natural.value
    if (supportsOrientation.value && bottomColor.value !== 'default') {
      options.orientation = { bottomColor: bottomColor.value }
      if (frontColor.value !== 'auto') options.orientation.frontColor = frontColor.value
    }
    const selectedSeed = seed(trainingSeed.value)
    const generated = await engine.generateTraining(trainingType.value, selectedSeed, options)
    await showNet(engine, generated.event_id, generated.algorithm, generated.scramble_type_id)
    const detail = [generated.scramble_type_id, t(`种子 ${generated.seed}`, `Seed ${generated.seed}`)]
    const selectedCase = trainingCases.value.find(({ id }) => id === generated.case_id)
    if (selectedCase) detail.push(selectedCase.label)
    if (generated.orientation) {
      const { bottomColor, frontColor } = generated.orientation
      detail.push(t(`底面 ${bottomColor} / 正面 ${frontColor}`, `Bottom ${bottomColor} / front ${frontColor}`))
    }
    generatedRun.value = { seed: selectedSeed, count: 1 }
    trainingDetail.value = detail.join(' · ')
  }, true)
}

function selectMultiBlindPuzzle(value: string | number) {
  const selected = multiBlindAlgorithms.value[Number(value) - 1]
  if (selected === undefined) return
  void run(async engine => {
    await showNet(engine, event.value, selected, eventLabel(event.value, english.value))
    algorithm.value = selected
  })
}

async function copyScramble() {
  const current = preview.value?.algorithm
  if (!current) return
  try {
    await navigator.clipboard.writeText(current)
    copied.value = 'scramble'
  } catch {
    reportError(new Error(t('无法复制，请选中公式手动复制。', 'Could not copy. Select the algorithm to copy it manually.')))
  }
}

function configurationQuery(activeMode: Mode) {
  const query = new URLSearchParams({ mode: activeMode })
  function set(key: string, value: number | string, fallback: number | string = '') {
    if (value !== fallback) query.set(key, String(value))
  }
  if (activeMode === 'standard') {
    query.set('event', event.value)
    set('input', algorithm.value, exampleAlgorithm(event.value))
    set('seed', eventSeed.value)
    if (event.value === '333mbld') set('count', blindCount.value, 3)
  } else if (activeMode === 'training') {
    query.set('type', trainingType.value)
    for (const id of selectedCases.value) query.append('case', id)
    if (natural.value) query.set('natural', '1')
    if (supportsOrientation.value) {
      set('bottom', bottomColor.value, 'default')
      set('front', frontColor.value, 'auto')
    }
    set('seed', trainingSeed.value)
  }
  return query
}

function stateQuery() {
  const query = configurationQuery(mode.value)
  const current = preview.value
  if (current && (mode.value !== 'standard' || generatedRun.value ||
    current.algorithm !== exampleAlgorithm(current.event) || algorithm.value !== current.algorithm)) {
    if (mode.value === 'standard' && event.value !== current.event) query.set('puzzle', event.value)
    if (mode.value === 'standard' && algorithm.value === current.algorithm) query.delete('input')
    else if (mode.value === 'standard') query.set('input', algorithm.value)
    query.set('event', current.event)
    query.set('alg', current.algorithm)
    if (generatedRun.value) {
      query.set('generatedSeed', String(generatedRun.value.seed))
      if (generatedRun.value.count > 1) query.set('generatedCount', String(generatedRun.value.count))
    }
  }
  return query
}

async function copyLink() {
  const query = stateQuery()
  const url = new URL(window.location.href)
  url.search = query.toString()
  url.hash = ''
  try {
    await navigator.clipboard.writeText(url.href)
    copied.value = 'config'
  } catch {
    reportError(new Error(t('无法复制链接。', 'Could not copy the link.')))
  }
}

async function restoreQuery(engine: AsyncEngine, query: URLSearchParams) {
  multiBlindAlgorithms.value = []
  trainingDetail.value = ''
  generatedRun.value = undefined
  preview.value = undefined
  const validEvent = (id: string | null) => events.value.some(item => item.id === id)
  const eventId = query.get('event')
  if (eventId !== null && !validEvent(eventId)) throw new Error(t('链接中的项目无效。', 'Unknown puzzle in link.'))
  const input = query.get('input')
  if (mode.value === 'standard') {
    const puzzle = query.get('puzzle') ?? eventId ?? '333'
    if (!validEvent(puzzle)) throw new Error(t('链接中的项目无效。', 'Unknown puzzle in link.'))
    event.value = puzzle
    algorithm.value = input ?? query.get('alg') ?? exampleAlgorithm(puzzle)
    eventSeed.value = query.get('seed') ?? ''
    blindCount.value = query.get('count') ?? 3
    if (!query.has('alg')) await standardPreview(engine)
  } else if (mode.value === 'training') {
    const type = query.get('type') ?? '333.pll'
    if (!trainingTypes.value.some(([id]) => id === type)) throw new Error(t('链接中的训练类型无效。', 'Unknown training type in link.'))
    trainingType.value = type
    await loadTrainingCases(engine)
    const cases = new Set(query.getAll('case'))
    selectedCases.value = trainingCases.value.filter(item => cases.has(item.id)).map(item => item.id)
    natural.value = query.get('natural') === '1'
    const bottom = query.get('bottom') as keyof typeof colors
    const front = query.get('front') as keyof typeof colors
    bottomColor.value = Object.hasOwn(colors, bottom) ? bottom : 'default'
    frontColor.value = Object.hasOwn(colors, front) ? front : 'auto'
    trainingSeed.value = query.get('seed') ?? ''
  }
  const applied = query.get('alg')
  if (applied === null) return

  const puzzle = eventId ?? '333'
  const label = mode.value === 'training' ? trainingType.value : eventLabel(puzzle, english.value)
  await showNet(engine, puzzle, applied, label)
  if (!query.has('generatedSeed')) return
  const generatedSeed = Number(query.get('generatedSeed'))
  const generatedCount = Number(query.get('generatedCount') ?? 1)
  if (!Number.isInteger(generatedSeed) || generatedSeed < 0 || generatedSeed > 0xffffffff ||
      !Number.isInteger(generatedCount) || generatedCount < 1 || generatedCount > 100) return
  generatedRun.value = { seed: generatedSeed, count: generatedCount }
  if (puzzle === '333mbld' && generatedCount > 1) {
    const batch = await engine.generateMultiBlind(generatedSeed, generatedCount)
    multiBlindAlgorithms.value = batch.map(item => item.algorithm)
  } else if (mode.value === 'training') {
    trainingDetail.value = t(`种子 ${generatedSeed}`, `Seed ${generatedSeed}`)
  }
}

const currentSettings = computed(() => stateQuery().toString())
watch([ready, busy, currentSettings], ([isReady, isBusy, settings]) => {
  if (disposed || !isReady || isBusy) return
  remembered[mode.value] = settings
  writeWorkbenchStorage(scrambleStorageKey, { mode: mode.value, ...remembered })
}, { flush: 'post' })

async function initialize() {
  if (busy.value || ready.value) return
  busy.value = true
  error.value = ''
  try {
    const { createWorkerClient } = await import('cubegin/worker')
    if (disposed) return
    client = createWorkerClient()
    const engine = client.engine
    const [eventList, types] = await Promise.all([
      engine.eventCatalog(), engine.typeCatalog(),
    ])
    if (disposed) return
    events.value = eventList
    trainingCatalog.value = types
    const stored = readWorkbenchStorage(scrambleStorageKey)
    remembered.standard = stored.standard ?? ''
    remembered.training = stored.training ?? ''
    const link = takeWorkbenchLink(router, scrambleLinkKeys)
    mode.value = (link ? link.get('mode') : stored.mode) === 'training' ? 'training' : 'standard'
    const settings = link ?? new URLSearchParams(remembered[mode.value])
    try {
      await restoreQuery(engine, settings)
    } catch (failure) {
      reportError(failure)
    }
    if (!disposed) ready.value = true
  } catch (failure) {
    client?.dispose()
    client = undefined
    reportError(failure)
  } finally {
    busy.value = false
  }
}

onMounted(initialize)
onBeforeUnmount(() => {
  disposed = true
  client?.dispose()
})
</script>

<template>
  <main class="workbench-page">
    <h1 class="sr-only">{{ title }}</h1>

    <div class="workbench-grid">
      <section ref="resultPanel" class="min-w-0 scroll-mt-3" :aria-label="t('打乱结果', 'Scramble results')">
        <div class="workbench-stage w-full">
          <div id="event-net" class="net-preview absolute inset-0 grid place-items-center p-8 sm:p-[9%]"
            :role="preview ? 'img' : undefined"
            :aria-label="preview && t(
              `${previewLabel} · 最终状态展开图 · ${preview.snapshot.solved ? '已还原' : '未还原'}`,
              `${previewLabel} · Final state net · ${preview.snapshot.solved ? 'Solved' : 'Scrambled'}`,
            )"
            v-html="netSvg"
          />
          <p v-if="busy" role="status"
            class="absolute inset-0 grid place-items-center bg-background/80 px-4 text-center text-sm text-muted-foreground">
            {{ ready ? t('正在处理…', 'Working…') : t('正在加载 SDK…', 'Loading SDK…') }}
          </p>
        </div>
      </section>

      <aside class="min-w-0" :aria-label="t('打乱设置', 'Scramble settings')">
        <Card class="workbench-settings gap-4 rounded-2xl border-0 p-5">
          <Tabs :model-value="mode" @update:model-value="changeMode" class="gap-4">
            <TabsList class="grid h-10 w-full grid-cols-2 gap-1 p-1" :aria-label="t('操作类型', 'Operation')">
              <TabsTrigger value="standard" class="min-w-0 px-2 text-xs sm:text-sm" :disabled="controlsDisabled">{{ t('标准打乱', 'Scramble') }}</TabsTrigger>
              <TabsTrigger value="training" class="min-w-0 px-2 text-xs sm:text-sm" :disabled="controlsDisabled">{{ t('训练打乱', 'Training') }}</TabsTrigger>
            </TabsList>

            <TabsContent value="standard">
              <fieldset :disabled="controlsDisabled" class="grid min-w-0 gap-4 border-t border-border pt-4">
                <PlaygroundSelect
                  id="event" v-model="event" :label="t('标准项目', 'Puzzle')" :disabled="controlsDisabled"
                  hide-label @update:model-value="changeEvent"
                >
                  <template #value>
                    <span class="flex items-center gap-2"><PuzzleEventIcon :event="event" />{{ eventLabel(event, english) }}</span>
                  </template>
                  <SelectItem v-for="item in events" :key="item.id" :value="item.id" :data-option="item.id">
                    <PuzzleEventIcon :event="item.id" />{{ eventLabel(item.id, english) }}
                  </SelectItem>
                </PlaygroundSelect>
                <PlaygroundSelect
                  v-if="multiBlindAlgorithms.length" id="multi-blind-puzzle" :model-value="String(activeMultiBlindIndex + 1)"
                  :label="t('预览魔方', 'Preview puzzle')" hide-label :disabled="controlsDisabled"
                  @update:model-value="selectMultiBlindPuzzle"
                >
                  <SelectItem v-for="(_, index) in multiBlindAlgorithms" :key="index" :value="String(index + 1)" :data-option="String(index + 1)">
                    {{ multiBlindLabel(index + 1) }}
                  </SelectItem>
                </PlaygroundSelect>
                <form class="relative" @submit.prevent="run(applyStandard, true)">
                  <Textarea id="event-algorithm" v-model="algorithm" rows="2" spellcheck="false"
                    :aria-label="t('项目公式', 'Algorithm')" :placeholder="t('输入公式', 'Enter an algorithm')"
                    class="field-sizing-content resize-y bg-background font-mono focus-visible:ring-0 supports-[field-sizing:content]:resize-none"
                    :class="{ 'pr-11': hasAlgorithmChanges }" />
                  <Button v-if="hasAlgorithmChanges" id="event-apply" type="submit" variant="secondary" size="icon-xs" class="absolute right-3 bottom-2"
                    :aria-label="t('查看最终状态', 'Preview final state')" :title="t('查看最终状态', 'Preview final state')">
                    <Check aria-hidden="true" />
                  </Button>
                </form>
                <PlaygroundDisclosure class="-mx-2 border-t border-border pt-2" :label="t('高级选项', 'Advanced options')" :disabled="controlsDisabled">
                  <div class="grid min-w-0 gap-3 px-2 py-2">
                    <div class="grid min-w-0 grid-cols-[6rem_minmax(0,1fr)] items-center gap-3">
                      <Label for="event-seed">{{ t('随机种子', 'Seed') }}</Label>
                      <Input id="event-seed" v-model="eventSeed" type="number" min="0" max="4294967295" :placeholder="t('留空随机生成', 'Random when empty')" class="bg-background" />
                    </div>
                    <div v-if="event === '333mbld'" class="grid min-w-0 grid-cols-[6rem_minmax(0,1fr)] items-center gap-3">
                      <Label for="blind-count">{{ t('多盲魔方数量', 'Multi-blind puzzle count') }}</Label>
                      <Input id="blind-count" v-model="blindCount" type="number" min="2" max="100" class="bg-background" />
                    </div>
                  </div>
                </PlaygroundDisclosure>
                <Button id="event-generate" class="w-full" @click="generateStandard">{{ t('生成项目打乱', 'Generate scramble') }}</Button>
              </fieldset>
            </TabsContent>

            <TabsContent value="training">
              <fieldset :disabled="controlsDisabled" class="grid min-w-0 gap-4 border-t border-border pt-4">
                <PlaygroundSelect
                  id="training-event" :model-value="trainingEvent" :label="t('训练项目', 'Training puzzle')" :disabled="controlsDisabled"
                  :summary="eventLabel(trainingEvent, english)" @update:model-value="changeTrainingEvent"
                >
                  <SelectItem v-for="id in trainingEvents" :key="id" :value="id" :data-option="id">{{ eventLabel(id, english) }}</SelectItem>
                </PlaygroundSelect>
                <PlaygroundSelect
                  id="training-type" v-model="trainingType" :label="t('训练类型', 'Training type')" :disabled="controlsDisabled"
                  :summary="trainingType" @update:model-value="run(loadTrainingCases)"
                >
                  <SelectGroup v-for="[group, items] in trainingGroups" :key="group">
                    <SelectLabel>{{ group }}</SelectLabel>
                    <SelectItem v-for="id in items" :key="id" :value="id" :data-option="id">{{ id }}</SelectItem>
                  </SelectGroup>
                </PlaygroundSelect>
                <div class="grid min-w-0 gap-1.5">
                  <PlaygroundSelect
                    id="training-cases" v-model="selectedCases" :label="t('限定案例（可多选）', 'Cases (multi-select)')"
                    :disabled="caseSelectionDisabled || controlsDisabled || !trainingCases.length" :summary="caseSummary"
                  >
                    <SelectItem v-for="item in trainingCases" :key="item.id" :value="item.id" :data-option="item.id">
                      {{ item.label }}
                    </SelectItem>
                  </PlaygroundSelect>
                  <Button v-if="!caseSelectionDisabled && selectedCases.length" id="training-clear-cases"
                    class="justify-self-start" variant="ghost" size="xs" type="button" @click="selectedCases = []">
                    {{ t('清除', 'Clear') }}
                  </Button>
                  <div v-if="trainingCases.length" class="mt-1 flex items-center gap-2">
                    <Checkbox id="natural" v-model="natural" :disabled="controlsDisabled" />
                    <Label for="natural">{{ t('按出现频率抽取案例', 'Draw cases by frequency') }}</Label>
                  </div>
                </div>
                <PlaygroundDisclosure class="-mx-2 border-t border-border pt-2" :label="t('高级选项', 'Advanced options')" :disabled="controlsDisabled">
                  <div class="grid min-w-0 gap-3 px-2 py-2">
                    <div class="grid min-w-0 grid-cols-[6rem_minmax(0,1fr)] items-center gap-3">
                      <Label for="training-seed">{{ t('训练随机种子', 'Training seed') }}</Label>
                      <Input id="training-seed" v-model="trainingSeed" type="number" min="0" max="4294967295" :placeholder="t('留空随机生成', 'Random when empty')" class="bg-background" />
                    </div>
                    <template v-if="supportsOrientation">
                      <PlaygroundSelect
                        id="bottom-color" v-model="bottomColor" :label="t('底面颜色', 'Bottom color')" :disabled="controlsDisabled"
                        :summary="bottomColor === 'default' ? t('默认朝向', 'Default orientation') : colors[bottomColor]?.[english ? 1 : 0]"
                      >
                        <SelectItem value="default">{{ t('默认朝向', 'Default orientation') }}</SelectItem>
                        <SelectItem v-for="(name, color) in colors" :key="color" :value="color" :data-option="color">{{ name[english ? 1 : 0] }}</SelectItem>
                      </PlaygroundSelect>
                      <PlaygroundSelect
                        id="front-color" v-model="frontColor" :label="t('正面颜色', 'Front color')"
                        :disabled="controlsDisabled || bottomColor === 'default'"
                        :summary="frontColor === 'auto' ? t('自动选择相邻颜色', 'Choose adjacent color automatically') : colors[frontColor]?.[english ? 1 : 0]"
                      >
                        <SelectItem value="auto">{{ t('自动选择相邻颜色', 'Choose adjacent color automatically') }}</SelectItem>
                        <SelectItem v-for="(name, color) in colors" :key="color" :value="color" :data-option="color">{{ name[english ? 1 : 0] }}</SelectItem>
                      </PlaygroundSelect>
                    </template>
                  </div>
                </PlaygroundDisclosure>
                <div v-if="preview" class="grid min-w-0 gap-1.5">
                  <code id="training-algorithm" class="block rounded-md bg-secondary/60 px-3 py-2 text-sm wrap-break-word whitespace-pre-wrap">{{ preview.algorithm }}</code>
                  <p v-if="trainingDetail" class="text-xs text-muted-foreground">{{ trainingDetail }}</p>
                </div>
                <Button id="training-generate" class="w-full" @click="generateTraining">{{ t('生成训练打乱', 'Generate training scramble') }}</Button>
              </fieldset>
            </TabsContent>
          </Tabs>
          <div class="grid gap-3 border-t border-border pt-3">
            <div class="grid grid-cols-2 gap-2">
              <Button variant="secondary" size="sm" class="px-2" :disabled="controlsDisabled || !preview?.algorithm || (mode === 'standard' && hasAlgorithmChanges)"
                :aria-label="copied === 'scramble' ? t('已复制打乱', 'Scramble copied') : t('复制打乱', 'Copy scramble')"
                @click="copyScramble">
                <Check v-if="copied === 'scramble'" aria-hidden="true" /><Copy v-else aria-hidden="true" />
                {{ t('复制打乱', 'Copy scramble') }}
              </Button>
              <Button variant="secondary" size="sm" class="px-2" :disabled="controlsDisabled" @click="copyLink"
                :aria-label="copied === 'config' ? t('已复制配置链接', 'Configuration link copied') : t('分享配置', 'Share configuration')"
                :title="t('复制配置链接', 'Copy configuration link')">
                <Check v-if="copied === 'config'" aria-hidden="true" /><Link2 v-else aria-hidden="true" />
                {{ t('分享配置', 'Share configuration') }}
              </Button>
            </div>
            <p v-if="error" id="workbench-error" role="alert" class="break-words text-sm text-destructive">{{ error }}</p>
            <Button v-if="error && !ready" variant="secondary" size="sm" @click="initialize">{{ t('重试', 'Retry') }}</Button>
          </div>
        </Card>
      </aside>
    </div>
  </main>
</template>

<style scoped>
.net-preview :deep(svg) {
  display: block;
  width: 100%;
  height: 100%;
  min-height: 0;
}
</style>
