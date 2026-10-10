<script setup lang="ts">
import { computed } from 'vue'
import type { Category } from '../lib/categories'
import { movementAmount, movementSubtitle, movementTitle } from '../lib/movementView'
import type { Movement } from '../lib/transactions'
import { ArrowLeftRight, Flag } from '@lucide/vue'
import CategoryDot from './CategoryDot.vue'

const props = defineProps<{ movement: Movement; category?: Category }>()
defineEmits<{ open: [] }>()
const income = computed(() => props.movement.kind === 'income' && !props.movement.deleted_at)
const cancelled = computed(() => !!props.movement.deleted_at)
const plain = computed(
  () => props.movement.kind === 'transfer' || props.movement.kind === 'opening_balance',
)
</script>

<template>
  <button
    type="button"
    class="movement-row"
    :class="{ 'is-cancelled': cancelled }"
    @click="$emit('open')"
  >
    <span v-if="plain" class="category-dot plain-dot" aria-hidden="true">
      <component :is="movement.kind === 'transfer' ? ArrowLeftRight : Flag" :size="20" />
    </span>
    <CategoryDot v-else :icon="category?.icon" :color="category?.color" :size="40" />
    <span class="movement-text">
      <span class="movement-title">{{ movementTitle(movement) }}</span>
      <span class="movement-sub">{{ movementSubtitle(movement) }}</span>
    </span>
    <span class="movement-amount tabular" :class="{ 'is-income': income }">
      {{ movementAmount(movement) }}
    </span>
  </button>
</template>
