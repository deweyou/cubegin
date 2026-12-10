<script setup lang="ts">
import type { AsyncEngine, WorkerClient } from 'cubegin/worker'
import { playgroundNames } from '#shared/utils/site-seo'
import type { SiteLanguage } from '#shared/utils/site-seo'
import { Button } from '~/components/ui/button'

const props = defineProps<{ language: SiteLanguage }>()
const t = (zh: string, en: string) => props.language === 'en' ? en : zh
const title = () => playgroundNames.renderPlayground[props.language]
useSiteSeo('renderPlayground', () => props.language, title,
  () => t('预览魔方公式，切换 3D 相机与案例视图，调整隐藏面距离。', 'Preview puzzle algorithms, switch 3D cameras and case views, and adjust hidden-face distances.'))

const engine = shallowRef<AsyncEngine>()
const error = ref('')
const busy = ref(false)
let client: WorkerClient | undefined
let disposed = false

async function initialize() {
  if (busy.value || disposed) return
  busy.value = true
  error.value = ''
  try {
    const { createWorkerClient } = await import('cubegin/worker')
    if (disposed) return
    client = createWorkerClient()
    await client.engine.version()
    if (!disposed) engine.value = client.engine
  } catch (failure) {
    client?.dispose()
    client = undefined
    if (!disposed) error.value = failure instanceof Error ? failure.message : String(failure)
  } finally {
    if (!disposed) busy.value = false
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
    <h1 class="sr-only">{{ title() }}</h1>
    <div v-if="error" class="grid justify-items-start gap-2 text-sm text-destructive">
      <p role="alert">{{ error }}</p>
      <Button type="button" variant="secondary" size="sm" @click="initialize">{{ t('重试', 'Retry') }}</Button>
    </div>
    <ClientOnly v-else>
      <LazyPlaygroundRenderWorkbench v-if="engine" :engine="engine" :language="language" />
      <p v-else role="status" class="text-sm text-muted-foreground">
        {{ t('正在加载渲染器…', 'Loading the renderer…') }}
      </p>
    </ClientOnly>
  </main>
</template>
