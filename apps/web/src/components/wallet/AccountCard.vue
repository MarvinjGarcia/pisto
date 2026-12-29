<script setup lang="ts">
import { computed } from 'vue'
import { ArrowLeftRight, Check, ChevronsUpDown, CreditCard } from '@lucide/vue'
import type { Account } from '../../lib/accounts'
import { accountBalance, accountCardPaint, accountDisplayIcon } from '../../lib/accountStyle'
import { formatAmount, splitAmount } from '../../lib/money'
import type { MoneyFlow } from '../../lib/wallet'
import CardPattern from './CardPattern.vue'

// La tarjeta de una cuenta, con su color y su fondo. Entera va delante en la billetera: qué es la cifra,
// lo que entró y salió este mes y el atajo que más se usa. En franja (`strip`) asoma detrás de otra, o
// va en el mazo abierto: solo el nombre y el saldo. En su propia pantalla y al editarla (`fixed`) no se
// toca, y su pie dice otra cosa.
const props = defineProps<{
  account: Account
  hidden: boolean
  strip?: boolean
  fixed?: boolean
  /** En el mazo abierto, la que va delante. */
  current?: boolean
  /** «2 de 7»: su lugar entre las cuentas. Tocarlo las abre todas. */
  counter?: string
  /** El mes abreviado («dic») y lo que se movió en él; sin ellos no se dice nada. */
  month?: string
  flow?: MoneyFlow
  action?: 'Transferir' | 'Pagar'
  /** Qué es y cuánto pesa: «Banco · 39 % de todo tu dinero». */
  note?: string
}>()
const emit = defineEmits<{ open: []; expand: []; act: []; step: [by: 1 | -1] }>()

const paint = computed(() => accountCardPaint(props.account))
const icon = computed(() => accountDisplayIcon(props.account.kind, props.account.icon))
const balance = computed(() => accountBalance(props.account, props.hidden))
const parts = computed(() => splitAmount(balance.value.amount, props.account.currency))
const money = (value: bigint) =>
  props.hidden ? '••••' : formatAmount(value, props.account.currency)
const spoken = computed(
  () =>
    `${props.account.name}, ${balance.value.label.toLowerCase()}, ${
      props.hidden ? 'oculto' : formatAmount(balance.value.amount, props.account.currency)
    }`,
)
const outLabel = computed(() =>
  props.account.kind === 'credit'
    ? `Compraste en ${props.month}.`
    : props.flow && props.flow.income > 0n
      ? 'Salió'
      : `Salió en ${props.month}.`,
)
</script>

<template>
  <div
    class="account-card"
    :class="{ 'is-strip': strip }"
    :style="{ '--card': paint.base, '--card-end': paint.end, '--card-ink': paint.ink }"
  >
    <CardPattern :design="account.card_design" />
    <button v-if="strip" type="button" class="card-strip" @click="emit('open')">
      <component :is="icon" :size="17" aria-hidden="true" />
      <span class="card-name">{{ account.name }}</span>
      <Check v-if="current" :size="16" aria-label="Va delante" />
      <span class="tabular">{{ money(BigInt(account.balance_minor)) }}</span>
    </button>
    <template v-else>
      <button
        v-if="!fixed"
        type="button"
        class="card-open"
        :aria-label="spoken"
        @click="emit('open')"
        @keydown.right.prevent="emit('step', 1)"
        @keydown.left.prevent="emit('step', -1)"
      />
      <div class="card-top">
        <span class="card-icon"><component :is="icon" :size="18" aria-hidden="true" /></span>
        <span class="card-name">{{ account.name }}</span>
        <button
          v-if="counter"
          type="button"
          class="card-pill"
          :aria-label="`Cuenta ${counter}. Ver todas las cuentas`"
          @click="emit('expand')"
        >
          {{ counter }} <ChevronsUpDown :size="14" aria-hidden="true" />
        </button>
      </div>
      <div class="card-balance" :aria-hidden="!fixed || undefined">
        <p class="card-soft">{{ balance.label }}</p>
        <p class="card-figure tabular">
          <span class="card-soft"
            >{{ parts.negative && !hidden ? '−' : '' }}{{ parts.symbol }}</span
          >
          <strong>{{ hidden ? '••••••' : parts.units }}</strong>
          <span v-if="!hidden" class="card-soft">{{ parts.cents }}</span>
        </p>
      </div>
      <div v-if="fixed" class="card-foot">
        <p class="card-soft">{{ note }}</p>
        <slot />
      </div>
      <div v-else-if="flow || action" class="card-foot">
        <Transition name="card-flow" mode="out-in">
          <p v-if="flow && !flow.income && !flow.expense" key="none" class="card-soft">
            Sin gastos ni ingresos en {{ month }}.
          </p>
          <dl v-else-if="flow" key="flow">
            <div v-if="flow.income">
              <dt>Entró en {{ month }}.</dt>
              <dd class="tabular">{{ money(flow.income) }}</dd>
            </div>
            <div v-if="flow.expense">
              <dt>{{ outLabel }}</dt>
              <dd class="tabular">{{ money(flow.expense) }}</dd>
            </div>
          </dl>
          <span v-else key="wait" />
        </Transition>
        <button v-if="action" type="button" class="card-action" @click="emit('act')">
          <component
            :is="account.kind === 'credit' ? CreditCard : ArrowLeftRight"
            :size="15"
            aria-hidden="true"
          />
          {{ action }}
        </button>
      </div>
    </template>
  </div>
</template>
