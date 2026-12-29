<script setup lang="ts">
import { computed, shallowRef, watch } from 'vue'
import { isotype, wordmark } from '../assets/brand.generated'
import { useThemeStore } from '../stores/theme'

// El logo se dibuja con `currentColor`: tinta sobre claro y «claro» sobre oscuro, como pide el kit de
// marca. Con `seasonal`, la p se viste con el accesorio de la temporada puesta; el kit pide al menos
// 32 px de alto. El accesorio sobresale: las letras no se encogen ni se corren de su margen.
const props = withDefaults(defineProps<{ mark?: 'wordmark' | 'isotype'; seasonal?: boolean }>(), {
  mark: 'wordmark',
})
const theme = useThemeStore()
const art = computed(() => (props.mark === 'isotype' ? isotype : wordmark))
const season = computed(() => (props.seasonal ? theme.season?.id : undefined))
const pieces = shallowRef<typeof import('../assets/brandSeasons.generated')>()
watch(
  season,
  async (id) => {
    if (!id || pieces.value) return
    try {
      pieces.value = await import('../assets/brandSeasons.generated')
    } catch {
      /* Sin conexión el logo sale sin accesorio. */
    }
  },
  { immediate: true },
)
const layers = computed(() => (season.value && pieces.value?.seasonLayers[season.value]) || [])
const shift = computed(() => (props.mark === 'isotype' ? 0 : (pieces.value?.wordmarkShift ?? 0)))
</script>

<template>
  <svg
    class="pisto-logo"
    :class="{ 'is-dressed': season }"
    role="img"
    aria-label="Pisto"
    :viewBox="art.viewBox"
    :style="{ aspectRatio: `${art.width} / ${art.height}` }"
  >
    <path fill="currentColor" fill-rule="evenodd" :d="art.d" />
    <g v-if="layers.length" class="logo-season" :transform="`translate(0 ${shift})`">
      <path
        v-for="(layer, index) in layers"
        :key="index"
        :fill="layer.color"
        fill-rule="evenodd"
        :d="layer.d"
      />
    </g>
  </svg>
</template>
