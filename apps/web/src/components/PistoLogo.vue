<script setup lang="ts">
import { computed } from 'vue'
import { isotype, wordmark } from '../assets/brand.generated'

// El logo se dibuja con `currentColor`: tinta sobre claro y «claro» sobre oscuro, como pide el kit de marca.
const props = withDefaults(defineProps<{ mark?: 'wordmark' | 'isotype' }>(), { mark: 'wordmark' })
const art = computed(() => (props.mark === 'isotype' ? isotype : wordmark))
</script>

<template>
  <svg
    class="pisto-logo"
    role="img"
    aria-label="Pisto"
    :viewBox="art.viewBox"
    :style="{ aspectRatio: `${art.width} / ${art.height}` }"
  >
    <path fill="currentColor" fill-rule="evenodd" :d="art.d" />
  </svg>
</template>
