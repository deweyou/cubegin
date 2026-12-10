<script setup lang="ts">
import { ColorPicker, parseColor } from '@ark-ui/vue/color-picker'
import type { Color } from '@ark-ui/vue/color-picker'
import { Button } from '~/components/ui/button'

defineProps<{ label: string, hueLabel: string, shortLabel?: string, swatchColor?: string, embedded?: boolean }>()
const color = defineModel<string>({ required: true })
const value = shallowRef(parseColor(color.value))

watch(color, next => {
  if (next !== value.value.toString('hex')) value.value = parseColor(next)
})

function updateColor(next: Color) {
  value.value = next
  color.value = next.toString('hex')
}
</script>

<template>
  <ColorPicker.Root :model-value="value" format="hsba" lazy-mount unmount-on-exit
    :positioning="{ placement: 'bottom-end', gutter: 6, strategy: 'fixed' }"
    @update:model-value="updateColor">
    <ColorPicker.Control>
      <ColorPicker.Trigger as-child>
        <Button type="button" :variant="embedded ? 'ghost' : 'outline'" :size="shortLabel ? 'sm' : 'icon-sm'"
          :class="['border-border shadow-none', shortLabel && 'w-full justify-start gap-1.5 px-1.5']" :aria-label="label" :title="label">
          <ColorPicker.ValueSwatch class="size-3.5 shrink-0 rounded-sm border border-black/15 dark:border-white/20"
            :class="{ 'border-dashed': swatchColor === 'transparent' }" :style="swatchColor ? { background: swatchColor } : undefined" aria-hidden="true" />
          <span v-if="shortLabel" class="font-mono text-xs">{{ shortLabel }}</span>
        </Button>
      </ColorPicker.Trigger>
    </ColorPicker.Control>

    <Teleport to="body">
      <ColorPicker.Positioner class="z-50">
        <ColorPicker.Content :aria-label="label"
          class="grid w-60 max-w-[calc(100vw-1rem)] gap-3 rounded-xl bg-background p-3 text-foreground shadow-md ring-1 ring-border">
          <ColorPicker.Area class="relative h-32 cursor-crosshair touch-none">
            <ColorPicker.AreaBackground class="size-full rounded-md" />
            <ColorPicker.AreaThumb class="size-4 rounded-full border-2 border-white bg-[var(--color)] shadow ring-1 ring-black/40 focus-visible:outline-2 focus-visible:outline-ring" />
          </ColorPicker.Area>
          <ColorPicker.ChannelSlider channel="hue" class="relative h-4 cursor-pointer touch-none">
            <ColorPicker.ChannelSliderTrack class="h-full rounded-full" />
            <ColorPicker.ChannelSliderThumb :aria-label="hueLabel"
              class="size-4 -translate-1/2 rounded-full border-2 border-white shadow ring-1 ring-black/40 focus-visible:outline-2 focus-visible:outline-ring" />
          </ColorPicker.ChannelSlider>
          <label class="flex items-center gap-3 text-xs font-medium text-muted-foreground">
            HEX
            <ColorPicker.ChannelInput channel="hex" spellcheck="false"
              class="h-8 w-full min-w-0 rounded-md border border-input bg-transparent px-2 font-mono text-sm text-foreground focus-visible:outline-2 focus-visible:outline-ring"
              aria-label="HEX" />
          </label>
          <slot name="options" />
        </ColorPicker.Content>
      </ColorPicker.Positioner>
    </Teleport>
  </ColorPicker.Root>
</template>
