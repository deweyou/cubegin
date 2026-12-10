<script setup lang="ts">
const props = defineProps<{ event: string }>()
const root = '../../../ios/Cubegin/Assets.xcassets'
const icons = import.meta.glob<string>(
  '../../../ios/Cubegin/Assets.xcassets/Event-{222,333,333bld,333oh,444,444bld,555,555bld,666,777,fto,sq1,minx,pyram,skewb,clock}.imageset/icon.svg',
  { eager: true, import: 'default', query: '?url' },
)
const icon = computed(() => {
  const event = props.event === '333fm' || props.event === '333mbld' ? '333' : props.event
  return icons[`${root}/Event-${event}.imageset/icon.svg`]
})
</script>

<template>
  <span v-if="icon" aria-hidden="true" class="inline-block size-4 shrink-0 bg-current"
    :style="{ maskImage: `url(${JSON.stringify(icon)})`, maskSize: 'contain', maskRepeat: 'no-repeat', maskPosition: 'center' }" />
</template>
