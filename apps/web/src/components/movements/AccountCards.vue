<script lang="ts">
/** Cómo quedará la cuenta al guardar: «Quedan L 2,229.00» o, si no alcanza, «Faltan L 363.21». */
export interface AccountPreview {
  text: string
  /** No alcanza: se avisa, pero no se impide. */
  short?: boolean
}
</script>

<script setup lang="ts">
import { nextTick, ref, watch } from 'vue'
import type { Account } from '../../lib/accounts'
import { accountCardPaint, accountDisplayIcon } from '../../lib/accountStyle'
import { formatAmount } from '../../lib/money'

// Las cuentas a la vista, como tarjetitas de su color: se elige de un toque. La elegida lleva un marco
// de tinta y dice cómo quedará. Es un grupo de botones de radio: las flechas pasan de una a otra.
const props = defineProps<{
  accounts: Account[]
  label: string
  name: string
  preview?: AccountPreview | null
  hidden: boolean
  disabled?: boolean
}>()
const model = defineModel<string>({ required: true })
/** Se tocó una, aunque ya fuera la elegida: tocar la que se propuso es quedarse con ella. */
const emit = defineEmits<{ pick: [] }>()

const balance = (account: Account) =>
  props.hidden ? '••••' : formatAmount(account.balance_minor, account.currency)
const paint = (account: Account) => {
  const { base, end, ink } = accountCardPaint(account)
  // Siempre con un poco de degradado: así de pequeña se lee como una tarjeta.
  return {
    '--card': base,
    '--card-end': end === base ? `color-mix(in srgb, ${base} 78%, #000)` : end,
    '--card-ink': ink,
  }
}
const row = ref<HTMLElement | null>(null)
watch(
  () => [model.value, props.accounts.length],
  async () => {
    await nextTick()
    const chosen = row.value?.querySelector<HTMLElement>('.is-selected')
    if (!chosen || !row.value?.scrollTo) return
    row.value.scrollTo({
      left: chosen.offsetLeft - (row.value.clientWidth - chosen.offsetWidth) / 2,
      behavior: 'smooth',
    })
  },
  { immediate: true },
)
</script>

<template>
  <fieldset class="mini-cards" :disabled="disabled">
    <legend class="visually-hidden">{{ label }}</legend>
    <div ref="row" class="mini-row">
      <label
        v-for="account in accounts"
        :key="account.id"
        class="mini-card"
        :class="{ 'is-selected': model === account.id }"
        :style="paint(account)"
      >
        <input
          v-model="model"
          type="radio"
          class="visually-hidden"
          :name="name"
          :value="account.id"
          @click="emit('pick')"
        />
        <span class="mini-face">
          <span class="mini-name">
            <component
              :is="accountDisplayIcon(account.kind, account.icon)"
              :size="14"
              aria-hidden="true"
            />
            <span>{{ account.name }}</span>
          </span>
          <Transition name="mini-swap" mode="out-in">
            <span
              v-if="model === account.id && preview"
              key="preview"
              class="mini-preview tabular"
              :class="{ 'is-short': preview.short }"
              >{{ preview.text }}</span
            >
            <span v-else key="balance" class="mini-balance tabular">{{ balance(account) }}</span>
          </Transition>
        </span>
      </label>
    </div>
  </fieldset>
</template>
