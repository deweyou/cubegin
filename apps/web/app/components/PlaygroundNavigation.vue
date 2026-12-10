<script setup lang="ts">
import { Check, ChevronDown } from '@lucide/vue'
import { DropdownMenuContent, DropdownMenuItem, DropdownMenuPortal, DropdownMenuRoot, DropdownMenuTrigger } from 'reka-ui'
import { localizedPaths, playgroundNames } from '#shared/utils/site-seo'
import type { SiteLanguage } from '#shared/utils/site-seo'

const props = defineProps<{ language: SiteLanguage }>()
const route = useRoute()
const pages = ['playground', 'renderPlayground'] as const

const activePage = computed(() => pages.find(page =>
  localizedPaths[page][props.language].replace(/\/$/, '') === route.path.replace(/\/$/, '')))
</script>

<template>
  <DropdownMenuRoot :modal="false">
    <DropdownMenuTrigger type="button"
      class="inline-flex min-h-10 items-center gap-1 rounded-lg px-2.5 text-sm font-semibold whitespace-nowrap text-muted-foreground hover:text-foreground focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring data-[state=open]:bg-secondary data-[active=true]:text-primary max-[540px]:px-1.5 max-[540px]:text-[.8125rem] max-[360px]:px-1"
      :data-active="activePage ? 'true' : undefined">
      {{ language === 'en' ? 'Playground' : '调试台' }}
      <ChevronDown aria-hidden="true" class="size-3.5 shrink-0" />
    </DropdownMenuTrigger>
    <DropdownMenuPortal>
      <DropdownMenuContent align="start" :side-offset="6"
        class="z-50 min-w-44 rounded-lg border border-border bg-background p-1 text-foreground shadow-md">
        <DropdownMenuItem v-for="page in pages" :key="page" as-child>
          <NuxtLink :to="localizedPaths[page][language]"
            :aria-current="activePage === page ? 'page' : undefined"
            class="flex min-h-9 cursor-pointer items-center justify-between gap-3 rounded-md px-2.5 py-1.5 text-sm outline-none data-[highlighted]:bg-secondary aria-[current=page]:font-semibold">
            {{ playgroundNames[page][language] }}
            <Check v-if="activePage === page" aria-hidden="true" class="size-4 shrink-0" />
          </NuxtLink>
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenuPortal>
  </DropdownMenuRoot>
</template>
