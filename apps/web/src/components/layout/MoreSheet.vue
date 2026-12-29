<script setup lang="ts">
import { computed } from 'vue'
import { X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { inboxLink, manageLinks, settingsLink } from '../../layouts/navigation'
import { backupIsOld, lastBackupText, readLastBackup } from '../../lib/lastBackup'
import { useWorkspace } from '../../modules/finance/workspace'
import { useInboxStore } from '../../stores/inbox'
import PendingBanner from '../inbox/PendingBanner.vue'

const props = defineProps<{ open: boolean; canWrite: boolean }>()
const emit = defineEmits<{ 'update:open': [value: boolean] }>()
const [accounts, categories, ...rest] = manageLinks
// Como en la app: Cuentas y Categorías, que se abren más, en grande; lo demás, en una lista.
// Con avisos por confirmar los anuncia la franja de arriba; sin ninguno, se llega a ellos desde la
// lista: ahí se conectan.
const inbox = useInboxStore()
const groups = computed(() => [
  { class: 'more-tiles', links: [accounts!, categories!] },
  {
    class: 'more-list',
    links: [...(props.canWrite && !inbox.count ? [inboxLink] : []), ...rest, settingsLink],
  },
])
/** Respaldos dice cuándo fue el último; si ya toca otro, en ámbar. */
const workspace = useWorkspace()
const last = computed(() =>
  props.open && workspace.value ? readLastBackup(workspace.value.id) : null,
)
const backups = manageLinks[3]!
</script>

<template>
  <DialogRoot :open="open" @update:open="(value) => emit('update:open', value)">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent class="sheet sheet-bottom">
        <div class="sheet-head">
          <DialogTitle class="sheet-title">Más</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar"
            ><X :size="20" aria-hidden="true"
          /></DialogClose>
        </div>
        <DialogDescription class="visually-hidden">
          Avisos del banco, cuentas, categorías, espacios, respaldos y configuración.
        </DialogDescription>
        <nav class="more-groups" aria-label="Más opciones">
          <PendingBanner compact @click="emit('update:open', false)" />
          <div v-for="group in groups" :key="group.class" :class="group.class">
            <RouterLink
              v-for="link in group.links"
              :key="link.to"
              :to="link.to"
              class="more-item"
              active-class="is-active"
              @click="emit('update:open', false)"
            >
              <component :is="link.icon" :size="22" aria-hidden="true" />
              <span class="more-name">{{ link.label }}</span>
              <span
                v-if="link === backups && last"
                class="more-hint"
                :class="{ 'is-old': backupIsOld(last) }"
              >
                Guardado {{ lastBackupText(last) }}
              </span>
              <span v-else class="more-hint">{{ link.hint }}</span>
            </RouterLink>
          </div>
        </nav>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
