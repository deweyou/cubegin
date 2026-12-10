<script setup lang="ts">
const props = defineProps<{
  id: string
  stage: 'f2l' | 'oll' | 'pll'
  facelets: string
  focus?: readonly number[]
  arrows?: readonly (readonly number[])[]
  label: string
}>()

const faceColors: Record<string, string> = {
  U: '#ffda44', R: '#df4149', F: '#26a26b', D: '#fff',
  L: '#ff9945', B: '#4089e5',
}
const neutral = 'var(--case-neutral)'
const cornerPieceStickers = [0, 2, 6, 8]
const positions = Array.from({ length: 9 }, (_, index) => ({
  x: 24 + (index % 3) * 22,
  y: 24 + Math.floor(index / 3) * 22,
}))
const sideFaces = [
  { base: 45, reverse: true, horizontal: true, start: true }, // Back
  { base: 9, reverse: true, horizontal: false, start: false }, // Right
  { base: 18, reverse: false, horizontal: true, start: false }, // Front
  { base: 36, reverse: false, horizontal: false, start: true }, // Left
]

// Project the URFDLB facelet rows as SVG faces. The narrow panels fold out from their shared edge.
const f2lFaces = [
  { transform: 'matrix(15 7.33 -15 7.33 56 13)', stickers: [0, 1, 2, 3, 4, 5, 6, 7, 8], shade: '#8491a2' },
  { transform: 'matrix(15 7.33 0 14.25 11 35)', stickers: [18, 19, 20, 21, 22, 23, 24, 25, 26], shade: '#687587' },
  { transform: 'matrix(15 -7.33 0 14.25 56 57)', stickers: [9, 10, 11, 12, 13, 14, 15, 16, 17], shade: '#536072' },
]
const f2lFoldedRows = [
  { transform: 'matrix(-15 7.33 -7 -3.5 51 10.5)', stickers: [36, 37, 38], shade: '#687587' },
  { transform: 'matrix(15 7.33 7 -3.5 61 10.5)', stickers: [47, 46, 45], shade: '#687587' },
  { transform: 'matrix(15 7.33 -5 4.25 10 81.5)', stickers: [27, 28, 29], shade: '#687587' },
]
const f2lPanels = computed(() => [
  ...f2lFoldedRows.filter(row => row.stickers.some(index => props.focus?.includes(index))),
  ...f2lFaces,
])

function stickerColor(index: number) {
  const face = props.facelets[index] ?? ''
  if (props.stage === 'oll' && face !== 'U') return neutral
  return faceColors[face] ?? neutral
}

const sides = sideFaces.flatMap(({ base, reverse, horizontal, start }) =>
  [0, 1, 2].map(column => {
    const index = base + (reverse ? 2 - column : column)
    const parallel = 24 + column * 22
    const perpendicular = start ? 16 : 90
    return {
      index,
      x: horizontal ? parallel : perpendicular,
      y: horizontal ? perpendicular : parallel,
      width: horizontal ? 20 : 6,
      height: horizontal ? 6 : 20,
    }
  }),
)

const arrowLines = computed(() => (props.arrows ?? []).flatMap(([from, to]) => {
  if (from === undefined || to === undefined) return []
  const start = positions[from]
  const end = positions[to]
  if (!start || !end) return []
  const isSwap = props.arrows?.some(([otherFrom, otherTo]) => otherFrom === to && otherTo === from)
  if (isSwap && from > to) return []
  const length = Math.hypot(end.x - start.x, end.y - start.y)
  const dx = (end.x - start.x) / length
  const dy = (end.y - start.y) / length
  return [{
    from, to, isSwap,
    x1: start.x + 10 + dx * 4,
    y1: start.y + 10 + dy * 4,
    x2: end.x + 10 - dx * 5,
    y2: end.y + 10 - dy * 5,
    kind: cornerPieceStickers.includes(from) ? 'corner' : 'edge',
  }]
}))
</script>

<template>
  <svg v-if="stage === 'f2l'" class="case-diagram" viewBox="-4 0 120 112" role="img" :aria-label="label">
    <g v-for="panel in f2lPanels" :key="panel.transform" :transform="panel.transform">
      <rect width="3" :height="panel.stickers.length / 3" rx=".12" fill="#303946" />
      <rect
        v-for="(index, cell) in panel.stickers"
        :key="index"
        :x="cell % 3 + .055"
        :y="Math.floor(cell / 3) + .055"
        width=".89"
        height=".89"
        rx=".12"
        :fill="focus?.includes(index) ? stickerColor(index) : panel.shade"
        :class="{ 'target-sticker': focus?.includes(index) }"
      />
    </g>
  </svg>
  <svg v-else class="case-diagram" viewBox="0 0 112 112" role="img" :aria-label="label">
    <defs v-if="arrowLines.length">
      <marker
        v-for="kind in ['corner', 'edge']"
        :id="`${id}-${kind}`"
        :key="kind"
        :class="kind"
        viewBox="0 0 8 8"
        refX="6"
        refY="4"
        markerWidth="4"
        markerHeight="4"
        orient="auto-start-reverse"
      >
        <path d="M1 1L7 4L1 7Z" fill="currentColor" />
      </marker>
    </defs>
    <rect x="22" y="22" width="68" height="68" rx="5" class="cube-body" />
    <rect
      v-for="({ x, y, index, width, height }) in sides"
      :key="index"
      class="case-sticker"
      v-bind="{ x, y, width, height }"
      rx="1.5"
      :fill="stickerColor(index)"
    />
    <rect
      v-for="({ x, y }, index) in positions"
      :key="index"
      class="case-sticker"
      v-bind="{ x, y }"
      width="20"
      height="20"
      rx="2.5"
      :fill="stickerColor(index)"
    />
    <line
      v-for="line in arrowLines"
      :key="`${line.from}-${line.to}`"
      :class="line.kind"
      :x1="line.x1"
      :y1="line.y1"
      :x2="line.x2"
      :y2="line.y2"
      fill="none"
      stroke="currentColor"
      stroke-width="1.6"
      :marker-start="line.isSwap ? `url(#${id}-${line.kind})` : undefined"
      :marker-end="`url(#${id}-${line.kind})`"
    />
  </svg>
</template>

<style scoped>
.case-diagram {
  --case-neutral: light-dark(#d8dfe8, #495566);
  display: block;
  width: 100%;
  max-width: 7.5rem;
  margin-inline: auto;
}

.cube-body { fill: light-dark(#4e5e72, #1c2633); }
.target-sticker { stroke: #303946; stroke-width: .035; }
.case-sticker { stroke: light-dark(#66758a, #263546); stroke-opacity: .45; stroke-width: .5; }
.corner { color: #8b2348; }
.edge { color: #163a62; }
</style>
