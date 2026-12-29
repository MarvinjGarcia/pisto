<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { ChevronsDownUp, Plus } from '@lucide/vue'
import { prefersReducedMotion } from '../../composables/useCountUp'
import type { Account } from '../../lib/accounts'
import { formatAmount } from '../../lib/money'
import { visibleStack, type MoneyFlow } from '../../lib/wallet'
import AccountCard from './AccountCard.vue'

// Las cuentas apiladas como en una billetera: la elegida delante, entera, y tres más asomando arriba.
// Deslizar la de delante (o las flechas del teclado) trae la siguiente; tocar una de atrás la trae al
// frente; «2 de 7» abre el mazo, con las que suman al total y las que van aparte. Abierto y cerrado son
// los mismos elementos: cada tarjeta viaja sola de un sitio al otro.
const props = defineProps<{
  /** Sin archivar, en el orden de Cuentas: es el orden del mazo. */
  accounts: Account[]
  front: string
  /** La moneda del total que se ve arriba: agrupa las cuentas con el mazo abierto. */
  currency: string
  hidden: boolean
  month: string
  flow?: MoneyFlow
  action?: 'Transferir' | 'Pagar'
  /** Archivadas que siguen sumando: sin ellas la suma de las demás no cuadraría con el total. */
  archived: Account[]
  canCreate: boolean
}>()
const emit = defineEmits<{
  select: [id: string]
  open: [account: Account]
  act: [account: Account]
}>()
const expanded = defineModel<boolean>('expanded', { default: false })

// Medidas en rem, para que crezcan con la letra del navegador.
const step = 2.5
const frontHeight = 12.5
const fanStep = 3.4
const fanLast = 3.75
const overlap = 1.6

const frontIndex = computed(() =>
  Math.max(
    0,
    props.accounts.findIndex((a) => a.id === props.front),
  ),
)
const frontCard = computed(() => props.accounts[frontIndex.value]!)

interface Spot {
  top: number
  height: number
  z: number
  shown: boolean
  group?: string
}
interface Note {
  key: string
  top: number
  height: number
  title?: string
}
const layout = computed(() => {
  const spots = new Map<string, Spot>()
  const notes: Note[] = []
  if (!expanded.value) {
    for (const account of props.accounts)
      spots.set(account.id, { top: 0, height: frontHeight, z: 0, shown: false })
    const order = visibleStack(props.accounts, frontIndex.value)
    order.forEach((account, position) =>
      spots.set(account.id, {
        top: position * step,
        height: frontHeight,
        z: position + 1,
        shown: true,
      }),
    )
    return { spots, notes, height: (order.length - 1) * step + frontHeight }
  }
  let y = 0
  let z = 1
  const note = (key: string, height: number, title?: string) => {
    notes.push({ key, top: y, height, title })
    y += height
  }
  const counts = (a: Account) => a.include_in_total && a.currency === props.currency
  for (const [key, title, accounts] of [
    ['counts', 'Suman a tu total', props.accounts.filter(counts)],
    ['apart', 'Aparte, no suman', props.accounts.filter((a) => !counts(a))],
  ] as const) {
    const archived = key === 'counts' && props.archived.length > 0
    if (!accounts.length && !archived) continue
    note(key, 2.9, `${title} · ${accounts.length}`)
    accounts.forEach((account, index) => {
      const last = index === accounts.length - 1
      spots.set(account.id, {
        top: y,
        height: last ? fanLast : fanStep + overlap,
        z: z++,
        shown: true,
        group: key,
      })
      y += last ? fanLast : fanStep
    })
    if (archived) note('archived', 2.9)
    y += 0.4
  }
  if (props.canCreate) {
    y += 0.5
    note('new', 3.25)
  }
  return { spots, notes, height: y }
})
const archivedText = computed(() => {
  const total = props.archived.reduce((sum, a) => sum + BigInt(a.balance_minor), 0n)
  const count = props.archived.length
  return `${count === 1 ? 'Una archivada también suma' : `${count} archivadas también suman`}: ${
    props.hidden ? '••••' : formatAmount(total, props.currency)
  }`
})

// ------------------------------------------------------------------ cambiar la de delante
const root = ref<HTMLElement | null>(null)
/** La tarjeta que tenía el foco se redibuja (entera o en franja): el foco pasa a la que va delante. */
async function keepFocus() {
  const inside = root.value?.contains(document.activeElement)
  await nextTick()
  if (inside)
    slots
      .get(frontCard.value.id)
      ?.querySelector<HTMLElement>('.card-open, .card-strip')
      ?.focus({ preventScroll: true })
}
function setExpanded(open: boolean) {
  if (expanded.value === open) return
  expanded.value = open
  void keepFocus()
}
const slots = new Map<string, HTMLElement>()
const keep = (id: string, el: unknown) => (el ? slots.set(id, el as HTMLElement) : slots.delete(id))
/** La que sale volando sigue entera hasta que llega al fondo del mazo. */
const flying = ref('')
const drag = ref(0)

function pick(account: Account) {
  if (account.id !== props.front) emit('select', account.id)
  expanded.value = false
  void keepFocus()
}
function shift(by: 1 | -1) {
  const count = props.accounts.length
  if (count < 2 || expanded.value) return
  const old = frontCard.value
  const from = `translate(${drag.value}px, ${layout.value.spots.get(old.id)!.top}rem) rotate(${drag.value / 45}deg)`
  const out = `translate(-118%, ${layout.value.spots.get(old.id)!.top}rem) rotate(-8deg)`
  drag.value = 0
  emit('select', props.accounts[(frontIndex.value + by + count) % count]!.id)
  void keepFocus()
  const element = slots.get(old.id)
  if (by < 0 || !element?.animate || prefersReducedMotion()) return
  // Hacia la izquierda: se va por ese lado y aparece al fondo, desde arriba.
  flying.value = old.id
  void nextTick(() => {
    const spot = layout.value.spots.get(old.id)!
    const landed = { zIndex: String(spot.z), opacity: spot.shown ? '1' : '0' }
    const flight = element.animate(
      [
        { transform: from, zIndex: '30', opacity: '1', easing: 'cubic-bezier(.4,0,.7,.6)' },
        { transform: out, zIndex: '30', opacity: '1', offset: 0.5 },
        {
          transform: `translate(0, ${spot.top - 2.5}rem)`,
          zIndex: landed.zIndex,
          opacity: '0',
          offset: 0.501,
          easing: 'cubic-bezier(.2,.8,.2,1)',
        },
        { transform: `translate(0, ${spot.top}rem)`, ...landed },
      ],
      { duration: 620 },
    )
    const land = () => {
      if (flying.value === old.id) flying.value = ''
    }
    flight.finished.then(land, land)
  })
}

let touch: { x: number; y: number } | null = null
const dragging = ref(false)
let swallow = false
function onDown(event: PointerEvent, id: string) {
  swallow = false
  if (event.pointerType !== 'touch' || expanded.value || id !== props.front) return
  if (props.accounts.length > 1) touch = { x: event.clientX, y: event.clientY }
}
function onMove(event: PointerEvent) {
  if (!touch) return
  const dx = event.clientX - touch.x
  if (!dragging.value) {
    if (Math.abs(dx) < 10 || Math.abs(dx) < Math.abs(event.clientY - touch.y)) return
    dragging.value = true
    ;(event.currentTarget as HTMLElement).setPointerCapture?.(event.pointerId)
  }
  drag.value = dx
}
function onUp() {
  if (dragging.value) {
    swallow = true // El toque fue para deslizar: no abre la cuenta.
    dragging.value = false
    if (Math.abs(drag.value) > 70) shift(drag.value < 0 ? 1 : -1)
  }
  touch = null
  drag.value = 0
}
function onClick(event: MouseEvent) {
  if (!swallow) return
  swallow = false
  event.stopPropagation()
  event.preventDefault()
}

// ------------------------------------------------------------------ un saldo que cambia
/** El importe de un movimiento nuevo cae sobre su tarjeta. */
const landing = ref<{ id: string; text: string; up: boolean; serial: number } | null>(null)
let serial = 0
watch(
  () => props.accounts,
  (now, before) => {
    const old = new Map(before.map((a) => [a.id, BigInt(a.balance_minor)]))
    for (const account of now) {
      const was = old.get(account.id)
      const delta = was === undefined ? 0n : BigInt(account.balance_minor) - was
      if (delta === 0n || props.hidden || !layout.value.spots.get(account.id)?.shown) continue
      landing.value = {
        id: account.id,
        text: formatAmount(delta, account.currency, { signed: true }),
        up: delta > 0n,
        serial: ++serial,
      }
    }
  },
)

const styleOf = (id: string) => {
  const spot = layout.value.spots.get(id)!
  const moved = id === props.front ? drag.value : 0
  return {
    height: `${spot.height}rem`,
    zIndex: spot.z,
    transform: `translate(${moved}px, ${spot.top}rem)${moved ? ` rotate(${moved / 45}deg)` : ''}`,
  }
}
</script>

<template>
  <div
    ref="root"
    class="wallet"
    :class="{ 'is-expanded': expanded, 'is-dragging': dragging }"
    :style="{ height: `${layout.height}rem` }"
    @keydown.esc="setExpanded(false)"
  >
    <TransitionGroup name="wallet-note">
      <div
        v-for="(note, index) in layout.notes"
        :key="note.key"
        class="wallet-note"
        :style="{ top: `${note.top}rem`, height: `${note.height}rem` }"
      >
        <template v-if="note.title">
          <h2 :id="`wallet-${note.key}`">{{ note.title }}</h2>
          <button
            v-if="index === 0"
            type="button"
            class="btn btn-ghost btn-small"
            @click="setExpanded(false)"
          >
            <ChevronsDownUp :size="16" aria-hidden="true" /> Cerrar
          </button>
        </template>
        <RouterLink
          v-else-if="note.key === 'archived'"
          to="/dashboard/accounts"
          class="muted small"
        >
          {{ archivedText }}
        </RouterLink>
        <RouterLink
          v-else
          class="btn wallet-new"
          :to="{ path: '/dashboard/accounts', query: { create: '1' } }"
        >
          <Plus :size="18" aria-hidden="true" /> Nueva cuenta
        </RouterLink>
      </div>
    </TransitionGroup>
    <ul aria-label="Tus cuentas">
      <li
        v-for="account in accounts"
        :key="account.id"
        :ref="(el) => keep(account.id, el)"
        class="wallet-slot"
        :class="{
          'is-away': !layout.spots.get(account.id)!.shown,
          'is-front': !expanded && account.id === frontCard.id,
          'is-landing': landing?.id === account.id,
        }"
        :style="styleOf(account.id)"
        :inert="!layout.spots.get(account.id)!.shown"
        :aria-describedby="expanded ? `wallet-${layout.spots.get(account.id)!.group}` : undefined"
        @pointerdown="onDown($event, account.id)"
        @pointermove="onMove"
        @pointerup="onUp"
        @pointercancel="onUp"
        @click.capture="onClick"
      >
        <AccountCard
          v-if="!expanded && (account.id === frontCard.id || account.id === flying)"
          :account="account"
          :hidden="hidden"
          :counter="accounts.length > 1 ? `${frontIndex + 1} de ${accounts.length}` : undefined"
          :month="month"
          :flow="account.id === frontCard.id ? flow : undefined"
          :action="account.id === frontCard.id ? action : undefined"
          @open="emit('open', account)"
          @expand="setExpanded(true)"
          @act="emit('act', account)"
          @step="shift"
        />
        <AccountCard
          v-else
          strip
          :account="account"
          :hidden="hidden"
          :current="expanded && account.id === frontCard.id"
          @open="pick(account)"
        />
        <span
          v-if="landing?.id === account.id"
          :key="landing.serial"
          class="wallet-landing tabular"
          :class="{ 'is-up': landing.up }"
          aria-hidden="true"
          @animationend="landing = null"
          >{{ landing.text }}</span
        >
      </li>
    </ul>
  </div>
</template>
