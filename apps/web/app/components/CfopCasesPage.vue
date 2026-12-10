<script setup lang="ts">
import caseCatalog from '~/data/cfop-cases.json'

const props = defineProps<{ language: 'zh-Hans' | 'en' }>()
const english = computed(() => props.language === 'en')
const route = useRoute()

const sets = [
  {
    id: 'f2l',
    name: ['前两层', 'First two layers'],
    description: [
      '从右前方看目标角块和棱块，必要时展开被遮住的贴纸。',
      'View the target corner and edge from the front right. Folded-out strips reveal hidden stickers.',
    ],
    viewLabel: ['三面图', 'three-face view'],
  },
  {
    id: 'oll',
    name: ['顶层定向', 'Orient the last layer'],
    description: ['黄色标出顶色贴纸，图中同时保留朝向侧面的顶色。', 'Yellow marks the top-color stickers, including those facing sideways.'],
    viewLabel: ['俯视图', 'top view'],
  },
  {
    id: 'pll',
    name: ['顶层换位', 'Permute the last layer'],
    description: ['侧面色条用于辨认位置。红色箭头指向角块的目标位置，蓝色箭头对应棱块。', 'Side colors identify the case. Red arrows show corner destinations and blue arrows show edge destinations.'],
    viewLabel: ['俯视图', 'top view'],
  },
] as const

type CaseSet = typeof sets[number]['id']
interface CubeCase {
  id: string
  label: string
  group: string
  alias?: string
  facelets: string
  focus?: number[]
  arrows?: number[][]
}

const catalog: Record<CaseSet, readonly CubeCase[]> = caseCatalog
const sections = sets.map(set => ({
  ...set,
  count: catalog[set.id].length,
  groups: [...new Set(catalog[set.id].map(entry => entry.group))]
    .map(name => ({ name, cases: catalog[set.id].filter(entry => entry.group === name) })),
}))
const count = sections.reduce((total, section) => total + section.count, 0)

const groupNames: Record<string, [string, string]> = {
  'Free Pairs': ['可直接插入', 'Ready to insert'],
  'Disconnected Pairs': ['角棱分离', 'Disconnected pairs'],
  'Connected Pairs': ['角棱相连', 'Connected pairs'],
  'Corner In Slot': ['角块在槽内', 'Corner in slot'],
  'Edge In Slot': ['棱块在槽内', 'Edge in slot'],
  'Pieces In Slot': ['角棱均在槽内', 'Both pieces in slot'],
  'Dot Case': ['点形', 'Dot'],
  'OCLL': ['顶层十字已成', 'Top cross solved'],
  'Lightning Shapes': ['闪电形', 'Lightning shapes'],
  'L Shapes': ['L 形', 'L shapes'],
  'Fish Shapes': ['鱼形', 'Fish shapes'],
  'Knight Move Shapes': ['马步形', 'Knight move shapes'],
  'Awkward Shapes': ['不规则形', 'Awkward shapes'],
  'P Shapes': ['P 形', 'P shapes'],
  'Line Shapes': ['一字形', 'Line shapes'],
  'Square Shapes': ['方块形', 'Square shapes'],
  'All Corners Oriented': ['顶角已定向', 'All corners oriented'],
  'T Shapes': ['T 形', 'T shapes'],
  'C Shapes': ['C 形', 'C shapes'],
  'W Shapes': ['W 形', 'W shapes'],
  'Adj Swap': ['邻角换位', 'Adjacent corner permutation'],
  'Opp Swap': ['对角换位', 'Diagonal corner permutation'],
  'EPLL': ['仅棱块换位', 'Edges only'],
}
const localeIndex = computed(() => english.value ? 1 : 0)
const heading = computed(() => english.value ? '3×3 CFOP Cases' : '三阶 CFOP 案例')
const description = computed(() => english.value
  ? `${count} F2L, OLL and PLL cases with recognition diagrams.`
  : `${count} 个 F2L、OLL 和 PLL 案例及识别图。`)

useSiteSeo('algorithms', () => props.language, () => `${heading.value} · Cubegin`, () => description.value)
</script>

<template>
  <main class="cfop-page">
    <header class="cfop-intro">
      <h1>{{ heading }}</h1>
      <p>{{ description }}</p>
      <nav class="case-nav" :aria-label="english ? 'Case sets' : '案例分组'">
        <NuxtLink
          v-for="section in sections"
          :key="section.id"
          :to="{ path: route.path, query: route.query, hash: `#${section.id}` }"
        >
          {{ section.id.toUpperCase() }} <span>{{ section.count }}</span>
        </NuxtLink>
      </nav>
    </header>

    <section
      v-for="section in sections"
      :id="section.id"
      :key="section.id"
      class="case-set"
      :aria-labelledby="`title-${section.id}`"
    >
      <header class="set-heading">
        <h2 :id="`title-${section.id}`">{{ section.id.toUpperCase() }} <span>{{ section.name[localeIndex] }}</span></h2>
        <p>{{ section.description[localeIndex] }}</p>
      </header>
      <div v-for="group in section.groups" :key="group.name" class="case-group">
        <h3>{{ groupNames[group.name]?.[localeIndex] ?? group.name }}</h3>
        <ul class="case-grid" :aria-label="groupNames[group.name]?.[localeIndex] ?? group.name">
          <li v-for="entry in group.cases" :id="entry.id" :key="entry.id" class="cube-case">
            <CfopCaseDiagram
              :id="entry.id"
              :stage="section.id"
              :facelets="entry.facelets"
              :focus="entry.focus"
              :arrows="entry.arrows"
              :label="english ? `${entry.label}, ${section.viewLabel[1]}` : `${entry.label} ${section.viewLabel[0]}`"
            />
            <div class="case-label">{{ section.id === 'pll' ? `${entry.label} Perm` : entry.label }}</div>
            <p v-if="entry.alias" class="case-alias">{{ entry.alias }}</p>
          </li>
        </ul>
      </div>
    </section>
    <p class="case-sources">
      {{ english ? 'Case references' : '案例参考' }}
      <a href="https://speedcubedb.com/a/3x3">SpeedCubeDB</a>
      <a href="https://github.com/andyjudson/cfop/tree/85e6e9566afde26dcb392ce847adfe6cbb84cd58">CFOP Learning App</a>
      <a href="/licenses/cfop-oll-aliases.txt">MIT</a>
    </p>
  </main>
</template>

<style scoped>
.cfop-page {
  width: min(66rem, calc(100% - 2rem));
  margin-inline: auto;
  padding-block: clamp(2rem, 6vw, 4.5rem) 4rem;
}

.cfop-intro h1 {
  font-size: clamp(2rem, 4vw, 3.5rem);
  font-weight: 750;
  line-height: 1.12;
  letter-spacing: -.035em;
}

.cfop-intro p, .set-heading p {
  margin-block-start: .75rem;
  color: var(--muted-foreground);
}

.case-nav {
  display: flex;
  flex-wrap: wrap;
  gap: .625rem;
  margin-block-start: 1.5rem;
}

.case-nav a {
  display: flex;
  align-items: center;
  gap: .55rem;
  padding: .5rem .875rem;
  border-radius: var(--radius);
  border: 1px solid var(--border);
  background: var(--background);
  font-size: .9375rem;
  font-weight: 700;
}

.case-nav a:hover { border-color: var(--primary); color: var(--primary); }
.case-nav span { color: var(--muted-foreground); font-size: .8125rem; font-variant-numeric: tabular-nums; }

.case-set {
  margin-block-start: 2.5rem;
  padding-block-start: 1.5rem;
  border-block-start: 1px solid var(--border);
  scroll-margin-block-start: 1rem;
}

.set-heading h2 { font-size: clamp(1.35rem, 3vw, 1.875rem); font-weight: 750; }
.set-heading h2 span { margin-inline-start: .35rem; font-weight: 600; }
.set-heading p { margin-block-start: .375rem; }

.case-group { margin-block-start: 1.375rem; }
.case-group h3 { margin-block-end: .625rem; font-weight: 650; }

.case-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 7.4rem), 1fr));
  gap: .625rem;
  list-style: none;
}

.cube-case {
  border: 1px solid var(--border);
  border-radius: var(--radius);
  padding: .4rem .45rem .75rem;
  background: var(--background);
  text-align: center;
}

.cube-case:target { border-color: var(--primary); }
.case-label { font-size: .9375rem; font-weight: 700; }
.case-alias { margin-block-start: .125rem; color: var(--muted-foreground); font-size: .8125rem; line-height: 1.3; }
.case-sources { margin-block-start: 2.5rem; color: var(--muted-foreground); font-size: .875rem; }
.case-sources a { display: inline-block; margin-inline-start: .5rem; text-decoration: underline; }
</style>
