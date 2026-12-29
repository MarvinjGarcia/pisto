<script setup lang="ts">
import { computed } from 'vue'
import type { Account } from '../lib/accounts'
import { accountCardPaint } from '../lib/accountStyle'

// La tarjeta de una cuenta, en miniatura: solo su color, para reconocerla junto a su nombre.
const props = defineProps<{ account?: Account }>()
const paint = computed(() => (props.account ? accountCardPaint(props.account) : null))
</script>

<template>
  <span
    v-if="paint"
    class="account-mark"
    :style="{ '--card': paint.base, '--card-end': paint.end }"
    aria-hidden="true"
  />
</template>
